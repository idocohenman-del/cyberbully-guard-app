import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/alert.dart';
import '../models/family.dart';
import '../models/summary.dart';
import '../models/test_alert.dart';
import 'child_protection.dart';
import 'friendly_errors.dart';
import 'network_errors.dart';
import 'protection_channel.dart';
import 'retry_policy.dart';
import 'server_features.dart';
import 'session.dart';

part 'api/api_core.dart';
part 'api/auth_api.dart';
part 'api/alerts_api.dart';
part 'api/family_api.dart';
part 'api/reports_api.dart';
part 'api/child_api.dart';

/// Every failed call throws this, with a message that is safe to show the user.
class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.kind = ApiErrorKind.server});

  final String message;
  final int? statusCode;
  final ApiErrorKind kind;

  bool get isNetwork => kind == ApiErrorKind.network;
  bool get isAuth => kind == ApiErrorKind.auth;

  @override
  String toString() => message;
}

enum ApiErrorKind { network, auth, server, unsupported }

/// Thin HTTP client for the FastAPI backend.
///
/// - one timeout policy (the free Render instance can take ~30-60 s to wake);
/// - a 401 anywhere logs the user out through [Session.expire];
/// - message text is never logged or cached here.
class ApiService {
  ApiService._();

  /// Tests only: answer requests with a fake (package:http/testing.dart MockClient).
  static http.Client? debugClient;

  static Future<Map<String, dynamic>> register({
    required String email,
    required String password,
    required String role,
    required String firstName,
    required String lastName,
    required String idNumber,
  }) =>
      _AuthApi.register(email: email, password: password, role: role, firstName: firstName, lastName: lastName, idNumber: idNumber);

  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) =>
      _AuthApi.login(email: email, password: password);

  static Future<void> updateFcmToken(String fcmToken) =>
      _AuthApi.updateFcmToken(fcmToken);

  /// Ends this phone's session on the server (best effort: never blocks the
  /// local sign-out). On a child's phone it also unpairs the device token.
  static Future<void> signOutOnServer({String? fcmToken}) =>
      _AuthApi.signOutOnServer(fcmToken: fcmToken);

  /// GET /health: {status, model_ready, model_source}. No sign-in needed.
  static Future<Map<String, dynamic>> health() =>
      _AuthApi.health();

  /// Everything stored about this account (GET /auth/export, 5 per hour).
  static Future<Map<String, dynamic>> exportData() =>
      _AuthApi.exportData();

  /// "Sign out everywhere" (lost phone): every session and device token ends.
  static Future<void> logoutEverywhere() =>
      _AuthApi.logoutEverywhere();

  /// Permanent. The server needs the password and the word DELETE.
  static Future<Map<String, dynamic>> deleteAccount(String password) =>
      _AuthApi.deleteAccount(password);

  /// Newest first. `before` = time of the oldest alert already shown (paging).
  /// Older servers ignore the query and return up to 500, which this method
  /// detects, so paging works with old and new servers.
  static Future<AlertPage> getAlerts({
    int limit = 50,
    DateTime? before,
    DateTime? since,
    String? childId,
    int? minSeverity,
  }) =>
      _AlertsApi.getAlerts(limit: limit, before: before, since: since, childId: childId, minSeverity: minSeverity);

  /// One alert (to open it from a tapped push). Needs GET /alerts/{id}.
  static Future<Alert> getAlert(String alertId) =>
      _AlertsApi.getAlert(alertId);

  static Future<void> markAlertRead(String alertId) =>
      _AlertsApi.markAlertRead(alertId);

  /// Back to unread (Undo after "Mark all read"): the server's status "new".
  static Future<void> markAlertUnread(String alertId) =>
      _AlertsApi.markAlertUnread(alertId);

  /// Deletes the alert and the stored message.
  static Future<void> deleteAlert(String alertId) =>
      _AlertsApi.deleteAlert(alertId);

  /// Resolved / false positive. Needs A's endpoint; throws [ApiErrorKind.unsupported]
  /// on servers that don't have it so the UI can explain instead of failing.
  ///
  /// [shareText]: the guardian ticked "share this message to improve
  /// detection" (default off). Only then does the server keep a copy of the
  /// text for retraining; otherwise only labels and scores are recorded.
  static Future<Map<String, dynamic>> setAlertStatus(
    String alertId,
    AlertStatus status, {
    String? note,
    bool shareText = false,
  }) =>
      _AlertsApi.setAlertStatus(alertId, status, note: note, shareText: shareText);

  /// Why the alert fired, in plain words. Never contains the message text.
  static Future<AlertExplanation> explainAlert(String alertId) =>
      _AlertsApi.explainAlert(alertId);

  /// Conversation coach for this alert. [ageBand] is kept on this phone only
  /// (the server never stores the child's age).
  static Future<CoachPlan> coach(String alertId, {String? ageBand}) =>
      _AlertsApi.coach(alertId, ageBand: ageBand);

  /// Same summary the daily push sends, for an in-app card.
  static Future<Map<String, dynamic>> digest({int hours = 24}) =>
      _AlertsApi.digest(hours: hours);

  /// [digest] as a model (the dashboard's "Today" card).
  static Future<Digest> digestSummary({int hours = 24}) =>
      _AlertsApi.digestSummary(hours: hours);

  /// Who keeps sending harmful messages, with a 7-day trend. No message text.
  static Future<List<SenderStat>> senders({int days = 30, String? childId}) =>
      _AlertsApi.senders(days: days, childId: childId);

  /// Idempotent on the server: returns the existing family if there is one.
  static Future<Map<String, dynamic>> createFamily() =>
      _FamilyApi.createFamily();

  /// Returns {} when the guardian has no family yet (404).
  static Future<Map<String, dynamic>> getFamily() =>
      _FamilyApi.getFamily();

  static Future<Map<String, dynamic>> joinFamily(String inviteCode) =>
      _FamilyApi.joinFamily(inviteCode);

  static Future<void> removeChild(String childId) =>
      _FamilyApi.removeChild(childId);

  static Future<List<dynamic>> getRegisteredChildren() =>
      _FamilyApi.getRegisteredChildren();

  static Future<Map<String, dynamic>> addRegisteredChild({
    required String firstName,
    required String lastName,
    required String idNumber,
  }) =>
      _FamilyApi.addRegisteredChild(firstName: firstName, lastName: lastName, idNumber: idNumber);

  static Future<void> removeRegisteredChild(String rcId) =>
      _FamilyApi.removeRegisteredChild(rcId);

  static Future<FamilySettings> getSettings() =>
      _FamilyApi.getSettings();

  /// Partial update: send only the changed keys. The server validates and
  /// answers 422 with a readable message for bad values.
  static Future<FamilySettings> updateSettings(Map<String, dynamic> changes) =>
      _FamilyApi.updateSettings(changes);

  /// New child invite code; children already linked stay linked.
  static Future<String> rotateInviteCode() =>
      _FamilyApi.rotateInviteCode();

  static Future<GuardiansInfo> getGuardians() =>
      _FamilyApi.getGuardians();

  /// One-time code for a second guardian, valid 48 h. Shown once only.
  static Future<Map<String, dynamic>> inviteGuardian() =>
      _FamilyApi.inviteGuardian();

  static Future<Map<String, dynamic>> joinAsGuardian(String code) =>
      _FamilyApi.joinAsGuardian(code);

  /// The owner removes a co-guardian, or a co-guardian leaves (own id).
  static Future<void> removeGuardian(String guardianId) =>
      _FamilyApi.removeGuardian(guardianId);

  static Future<List<ChildDevice>> getDevices() =>
      _FamilyApi.getDevices();

  static Future<void> revokeDevice(String deviceId) =>
      _FamilyApi.revokeDevice(deviceId);

  static Future<List<CheckInTemplate>> checkinTemplates() =>
      _ReportsApi.checkinTemplates();

  static Future<Map<String, dynamic>> sendCheckin(String childId,
          {String? templateId, String? message}) =>
      _ReportsApi.sendCheckin(childId, templateId: templateId, message: message);

  /// [limit]: the server returns at most this many, newest first (it
  /// defaults to 100 and allows up to 500).
  static Future<List<CheckIn>> listCheckins({String? childId, int days = 30, int? limit}) =>
      _ReportsApi.listCheckins(childId: childId, days: days, limit: limit);

  static Future<void> ackCheckin(String id) =>
      _ReportsApi.ackCheckin(id);

  static Future<WellbeingReport> wellbeing({int days = 7, String? childId}) =>
      _ReportsApi.wellbeing(days: days, childId: childId);

  static Future<RiskInsights> insights({int days = 30, String? childId}) =>
      _ReportsApi.insights(days: days, childId: childId);

  /// null = not linked to a family yet (server answers 404).
  static Future<Map<String, dynamic>?> getChildStatus() =>
      _ChildApi.getChildStatus();

  /// "I need help" from the child. Contains no message text, only an optional
  /// short note the child typed themselves (the server never puts it in a push).
  ///
  /// Uses the phone's device token first, so asking for help works even when
  /// the child's sign-in has run out. Returns how many guardians were notified.
  static Future<int> sendHelpRequest({String? note}) =>
      _ChildApi.sendHelpRequest(note: note);

  /// The pending "I need help" whose device token was refused, sent with the
  /// child's own sign-in. Returns how many guardians were notified.
  static Future<int> sendHelpWithSession(String? note) =>
      _ChildApi.sendHelpWithSession(note);

  /// Shown when "I need help" was kept for later (see [sendHelpRequest]).
  static const helpQueuedMessage = _ChildApi.helpQueuedMessage;

  /// The child's "Test protection" button: the server runs its model on a
  /// fixed sample (nothing from this phone is sent) and pushes every guardian
  /// a notification marked TEST. Uses the phone's device token first, the same
  /// credentials the background sender uses, so it tests that path too.
  static Future<TestAlertResult> sendTestAlert() =>
      _ChildApi.sendTestAlert();

  /// "I'm OK" from the child (no push; the guardian sees it in the app).
  static Future<void> sendOkSignal() =>
      _ChildApi.sendOkSignal();

  static Future<List<PendingCheckIn>> pendingCheckins() =>
      _ChildApi.pendingCheckins();

  /// [response]: ok / talk / help. Returns how many guardians were notified.
  static Future<int> replyCheckin(String id, String response, {String? note}) =>
      _ChildApi.replyCheckin(id, response, note: note);

  /// Which apps the guardian wants checked (empty = all supported apps).
  static Future<Map<String, dynamic>> childConfig({String? token}) =>
      _ChildApi.childConfig(token: token);

  /// Pairs this phone: a long-lived, revocable token for the native sender.
  /// Needs the child's normal sign-in. [replaces] = this phone's old device id.
  static Future<Map<String, dynamic>> registerDevice({String? name, String? replaces}) =>
      _ChildApi.registerDevice(name: name, replaces: replaces);
}
