// Typed views of the v3 / Round 3 server responses (see the API repo's
// docs/API_CHANGES.md). Every parser is defensive: a missing or oddly typed
// field falls back to a safe default instead of throwing, so a newer or older
// server never crashes a screen.

DateTime? parseServerTime(Object? raw) {
  if (raw is! String || raw.isEmpty) return null;
  final hasZone = raw.endsWith('Z') || RegExp(r'[+-]\d\d:?\d\d$').hasMatch(raw);
  return DateTime.tryParse(hasZone ? raw : '${raw}Z')?.toLocal();
}

String _s(Object? v, [String fallback = '']) => v is String ? v : fallback;
int _i(Object? v, [int fallback = 0]) => v is num ? v.toInt() : fallback;
bool _b(Object? v, [bool fallback = false]) => v is bool ? v : fallback;
List<String> _strings(Object? v) =>
    v is List ? v.whereType<String>().toList(growable: false) : const <String>[];
Map<String, dynamic> _map(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};
List<Map<String, dynamic>> _maps(Object? v) => v is List
    ? v.whereType<Map>().map((m) => m.cast<String, dynamic>()).toList(growable: false)
    : const [];
Map<String, int> _counts(Object? v) => {
      for (final e in _map(v).entries)
        if (e.value is num) e.key: (e.value as num).toInt(),
    };

// ── Explain this alert ──────────────────────────────────────────────────────

class ExplainedCategory {
  const ExplainedCategory(this.category, this.description, this.confidence, this.score);
  final String category;
  final String description;
  final String confidence; // "very likely" / "likely" / "possible" / "flagged"
  final double? score;
}

class AlertExplanation {
  const AlertExplanation({
    required this.headline,
    required this.categories,
    required this.severityLabel,
    required this.reasons,
    required this.suggestions,
    required this.caveat,
  });

  final String headline;
  final List<ExplainedCategory> categories;
  final String severityLabel;
  final List<String> reasons;
  final List<String> suggestions;
  final String caveat;

  factory AlertExplanation.fromJson(Map<String, dynamic> j) {
    final sev = _map(j['severity']);
    return AlertExplanation(
      headline: _s(j['headline']),
      categories: [
        for (final c in _maps(j['categories']))
          ExplainedCategory(_s(c['category'], 'bullying'), _s(c['description']),
              _s(c['confidence'], 'flagged'), (c['score'] as num?)?.toDouble()),
      ],
      severityLabel: _s(sev['label']),
      reasons: _strings(sev['reasons']),
      suggestions: _strings(j['suggestions']),
      caveat: _s(j['caveat']),
    );
  }
}

// ── Conversation coach ──────────────────────────────────────────────────────

class CoachResource {
  const CoachResource(this.name, this.contact, this.when, this.region);
  final String name;
  final String contact;
  final String when;
  final String region;
}

class CoachPlan {
  const CoachPlan({
    required this.ageBand,
    required this.ageBands,
    required this.urgent,
    required this.urgentNote,
    required this.tone,
    required this.beforeYouStart,
    required this.openers,
    required this.listenFor,
    required this.avoid,
    required this.nextSteps,
    required this.ifNotReady,
    required this.resources,
    required this.privacy,
  });

  final String ageBand;
  final List<String> ageBands;
  final bool urgent;
  final String? urgentNote;
  final String tone;
  final List<String> beforeYouStart;
  final List<String> openers;
  final List<String> listenFor;
  final List<String> avoid;
  final List<String> nextSteps;
  final List<String> ifNotReady;
  final List<CoachResource> resources;
  final String privacy;

  factory CoachPlan.fromJson(Map<String, dynamic> j) => CoachPlan(
        ageBand: _s(j['age_band'], '11-13'),
        ageBands: _strings(j['age_bands']).isEmpty
            ? const ['8-10', '11-13', '14-17']
            : _strings(j['age_bands']),
        urgent: _b(j['urgent']),
        urgentNote: j['urgent_note'] as String?,
        tone: _s(j['tone']),
        beforeYouStart: _strings(j['before_you_start']),
        openers: _strings(j['openers']),
        listenFor: _strings(j['listen_for']),
        avoid: _strings(j['avoid']),
        nextSteps: _strings(j['next_steps']),
        ifNotReady: _strings(j['if_not_ready']),
        resources: [
          for (final r in _maps(j['resources']))
            CoachResource(_s(r['name']), _s(r['contact']), _s(r['when']), _s(r['region'])),
        ],
        privacy: _s(j['privacy']),
      );
}

// ── Family settings ─────────────────────────────────────────────────────────

/// The server owns validation; this class only mirrors the JSON so the screen
/// can edit a copy and send back the changed keys.
class FamilySettings {
  FamilySettings(this.raw, this.limits);

  final Map<String, dynamic> raw;
  final Map<String, dynamic> limits;

  factory FamilySettings.fromJson(Map<String, dynamic> j) => FamilySettings(
        Map<String, dynamic>.from(_map(j['settings'])),
        Map<String, dynamic>.from(_map(j['limits'])),
      );

  Map<String, String> get sensitivity =>
      {for (final e in _map(raw['sensitivity']).entries) e.key: _s(e.value, 'normal')};
  String get pushMode => _s(raw['push_mode'], 'instant');
  Map<String, dynamic> get quietHours => Map<String, dynamic>.from(_map(raw['quiet_hours']));
  Map<String, dynamic> get schoolHours => Map<String, dynamic>.from(_map(raw['school_hours']));
  bool get dailyDigest => _b(raw['daily_digest']);
  int get digestHour => _i(raw['digest_hour'], 19);
  List<String> get monitoredApps => _strings(raw['monitored_apps']);
  int get retentionDays => _i(raw['retention_days'], 30);
  bool get checkinsEnabled => _b(raw['checkins_enabled'], true);
  bool get catchupPush => _b(raw['catchup_push'], true);
  bool get healthAlerts => _b(raw['health_alerts'], true);
  bool get hasSchoolHours => raw.containsKey('school_hours');

  int get maxRetentionDays => _i(limits['max_retention_days'], 30);
  List<String> get categories => _strings(limits['categories']).isEmpty
      ? sensitivity.keys.toList()
      : _strings(limits['categories']);
  List<String> get cannotBeOff => _strings(limits['cannot_be_off']).isEmpty
      ? const ['threat', 'self_harm']
      : _strings(limits['cannot_be_off']);
  List<String> get appNames => _strings(limits['app_names']).isEmpty
      ? const ['WhatsApp', 'Instagram', 'TikTok', 'Snapchat', 'Telegram', 'Discord', 'Messages']
      : _strings(limits['app_names']);
}

// ── Wellbeing report ────────────────────────────────────────────────────────

class DayCount {
  const DayCount(this.date, this.alerts);
  final String date; // yyyy-mm-dd, the family's local date
  final int alerts;
}

class ChildWellbeing {
  const ChildWellbeing({
    required this.childId,
    required this.firstName,
    required this.alertsTotal,
    required this.previousTotal,
    required this.trend,
    required this.byCategory,
    required this.bySeverity,
    required this.byDay,
    required this.topApps,
    required this.repeatSenders,
    required this.helpRequests,
    required this.checkinsSent,
    required this.checkinsAnswered,
    required this.falsePositives,
    required this.summary,
  });

  final String childId;
  final String firstName;
  final int alertsTotal;
  final int previousTotal;
  final String trend; // new / up / down / steady
  final Map<String, int> byCategory;
  final Map<String, int> bySeverity; // "1" / "2" / "3"
  final List<DayCount> byDay;
  final List<MapEntry<String, int>> topApps;
  final int repeatSenders;
  final int helpRequests;
  final int checkinsSent;
  final int checkinsAnswered;
  final int falsePositives;
  final List<String> summary;

  factory ChildWellbeing.fromJson(Map<String, dynamic> j) => ChildWellbeing(
        childId: _s(j['child_id']),
        firstName: _s(j['first_name'], 'Child'),
        alertsTotal: _i(j['alerts_total']),
        previousTotal: _i(j['previous_period_total']),
        trend: _s(j['trend'], 'steady'),
        byCategory: _counts(j['by_category']),
        bySeverity: _counts(j['by_severity']),
        byDay: [for (final d in _maps(j['by_day'])) DayCount(_s(d['date']), _i(d['alerts']))],
        topApps: [for (final a in _maps(j['top_apps'])) MapEntry(_s(a['app'], 'Unknown'), _i(a['alerts']))],
        repeatSenders: _i(j['repeat_senders']),
        helpRequests: _i(j['help_requests']),
        checkinsSent: _i(j['checkins_sent']),
        checkinsAnswered: _i(j['checkins_answered']),
        falsePositives: _i(j['false_positives']),
        summary: _strings(j['summary']),
      );
}

class WellbeingReport {
  const WellbeingReport(this.days, this.children, this.comparisonComplete);
  final int days;
  final List<ChildWellbeing> children;
  final bool comparisonComplete;

  factory WellbeingReport.fromJson(Map<String, dynamic> j) => WellbeingReport(
        _i(_map(j['period'])['days'], 7),
        [for (final c in _maps(j['children'])) ChildWellbeing.fromJson(c)],
        _b(j['comparison_complete'], true),
      );
}

// ── Risk insights ───────────────────────────────────────────────────────────

class AppInsight {
  const AppInsight({
    required this.app,
    required this.alerts,
    required this.share,
    required this.high,
    required this.topCategory,
    required this.peakBand,
    required this.lateShare,
  });

  final String app;
  final int alerts;
  final int share; // percent
  final int high;
  final String? topCategory;
  final String peakBand;
  final int lateShare; // percent

  factory AppInsight.fromJson(Map<String, dynamic> j) => AppInsight(
        app: _s(j['app'], 'Unknown app'),
        alerts: _i(j['alerts']),
        share: _i(j['share']),
        high: _i(j['high']),
        topCategory: j['top_category'] as String?,
        peakBand: _s(j['peak_band']),
        lateShare: _i(j['late_share']),
      );
}

class BandCount {
  const BandCount(this.band, this.label, this.alerts);
  final String band;
  final String label;
  final int alerts;
}

class RiskInsights {
  const RiskInsights({
    required this.days,
    required this.total,
    required this.apps,
    required this.bands,
    required this.byHour,
    required this.insights,
    required this.lateShare,
    required this.schoolShare,
  });

  final int days;
  final int total;
  final List<AppInsight> apps;
  final List<BandCount> bands;
  final List<int> byHour; // 24 entries, local hours
  final List<String> insights;
  final int lateShare;
  final int schoolShare;

  factory RiskInsights.fromJson(Map<String, dynamic> j) {
    final hours = (j['by_hour'] is List)
        ? (j['by_hour'] as List).map((v) => v is num ? v.toInt() : 0).toList()
        : <int>[];
    return RiskInsights(
      days: _i(j['days'], 30),
      total: _i(j['total']),
      apps: [for (final a in _maps(j['apps'])) AppInsight.fromJson(a)],
      bands: [
        for (final b in _maps(j['bands'])) BandCount(_s(b['band']), _s(b['label']), _i(b['alerts'])),
      ],
      byHour: hours.length == 24 ? hours : List<int>.filled(24, 0),
      insights: _strings(j['insights']),
      lateShare: _i(j['late_share']),
      schoolShare: _i(j['school_share']),
    );
  }
}

// ── Check-ins ───────────────────────────────────────────────────────────────

class CheckInTemplate {
  const CheckInTemplate(this.id, this.text);
  final String id;
  final String text;
}

/// A guardian's check-in, or the child's own "I'm OK" / "I need help".
class CheckIn {
  const CheckIn({
    required this.id,
    required this.childId,
    required this.childName,
    required this.fromChild,
    required this.message,
    required this.response,
    required this.note,
    required this.createdAt,
    required this.respondedAt,
    required this.acknowledged,
  });

  final String id;
  final String childId;
  final String childName;
  final bool fromChild;
  final String? message;
  final String? response; // ok / talk / help / null (not answered)
  final String? note;
  final DateTime? createdAt;
  final DateTime? respondedAt;
  final bool acknowledged;

  bool get isHelp => response == 'help';
  bool get needsAck => !acknowledged && (fromChild || (response != null && response != 'ok'));

  factory CheckIn.fromJson(Map<String, dynamic> j) => CheckIn(
        id: _s(j['id']),
        childId: _s(j['child_id']),
        childName: _s(j['child_first_name'], 'Your child'),
        fromChild: j['initiator'] == 'child',
        message: j['message'] as String?,
        response: j['response'] as String?,
        note: j['note'] as String?,
        createdAt: parseServerTime(j['created_at']),
        respondedAt: parseServerTime(j['responded_at']),
        acknowledged: _b(j['acknowledged']),
      );
}

class PendingCheckIn {
  const PendingCheckIn(this.id, this.from, this.message, this.createdAt);
  final String id;
  final String from;
  final String message;
  final DateTime? createdAt;

  factory PendingCheckIn.fromJson(Map<String, dynamic> j) => PendingCheckIn(
        _s(j['id']),
        _s(j['from'], 'Your guardian'),
        _s(j['message']),
        parseServerTime(j['created_at']),
      );
}

// ── Co-guardians ────────────────────────────────────────────────────────────

class Guardian {
  const Guardian(this.id, this.name, this.email, this.isOwner, this.isMe);
  final String id;
  final String name;
  final String email;
  final bool isOwner;
  final bool isMe;
}

class GuardiansInfo {
  const GuardiansInfo(this.guardians, this.invitePending, this.inviteExpiresAt);
  final List<Guardian> guardians;
  final bool invitePending;
  final DateTime? inviteExpiresAt;

  bool get iAmOwner => guardians.any((g) => g.isMe && g.isOwner);

  factory GuardiansInfo.fromJson(Map<String, dynamic> j) => GuardiansInfo(
        [
          for (final g in _maps(j['guardians']))
            Guardian(
              _s(g['id']),
              '${_s(g['first_name'])} ${_s(g['last_name'])}'.trim(),
              _s(g['email']),
              _b(g['is_owner']),
              _b(g['is_me']),
            ),
        ],
        _b(j['invite_pending']),
        parseServerTime(j['invite_expires_at']),
      );
}

// ── Child phones ────────────────────────────────────────────────────────────

/// on / attention / off / silent / unknown (see the server's api/devices.py).
class Protection {
  const Protection(this.state, this.on, this.reasons);
  final String state;
  final bool? on;
  final List<String> reasons;

  static const unknown = Protection('unknown', null, []);

  bool get needsAttention => state == 'off' || state == 'silent' || state == 'attention';

  String get label => switch (state) {
        'on' => 'Protected',
        'attention' => 'Protected, could be better',
        'off' => 'Protection is off',
        'silent' => 'Phone is not checking in',
        _ => 'Waiting for the phone',
      };

  factory Protection.fromJson(Object? v) {
    final j = _map(v);
    if (j.isEmpty) return unknown;
    return Protection(_s(j['state'], 'unknown'), j['protection_on'] as bool?, _strings(j['reasons']));
  }
}

class ChildDevice {
  const ChildDevice({
    required this.id,
    required this.childId,
    required this.childName,
    required this.name,
    required this.paired,
    required this.createdAt,
    required this.lastHeartbeatAt,
    required this.appVersion,
    required this.protection,
    this.androidSdk,
  });

  final String id;
  final String childId;
  final String childName;
  final String name;
  final bool paired;
  final DateTime? createdAt;
  final DateTime? lastHeartbeatAt;
  final String? appVersion;
  final Protection protection;

  /// Android API level from the phone's heartbeat (null = not reported).
  final int? androidSdk;

  /// "Android 14", or null when unknown.
  String? get androidLabel => androidVersionLabel(androidSdk);

  factory ChildDevice.fromJson(Map<String, dynamic> j) => ChildDevice(
        id: _s(j['id']),
        childId: _s(j['child_id']),
        childName: _s(j['child_first_name'], 'Child'),
        name: _s(j['name'], 'Phone'),
        paired: _b(j['paired'], true),
        createdAt: parseServerTime(j['created_at']),
        lastHeartbeatAt: parseServerTime(j['last_heartbeat_at']),
        appVersion: j['app_version'] is String ? j['app_version'] as String : null,
        protection: Protection.fromJson(j['protection']),
        androidSdk: j['android_sdk'] is num ? (j['android_sdk'] as num).toInt() : null,
      );
}

/// Android API level -> marketing version ("Android 14"). Unknown levels
/// show the level itself. null for null.
String? androidVersionLabel(int? sdk) {
  if (sdk == null || sdk <= 0) return null;
  const names = {
    21: '5.0', 22: '5.1', 23: '6', 24: '7.0', 25: '7.1', 26: '8.0', 27: '8.1', 28: '9',
    29: '10', 30: '11', 31: '12', 32: '12L', 33: '13', 34: '14', 35: '15', 36: '16',
  };
  final n = names[sdk];
  return n == null ? 'Android (API $sdk)' : 'Android $n';
}
