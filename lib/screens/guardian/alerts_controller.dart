import 'package:flutter/foundation.dart';

import '../../models/alert.dart';
import '../../services/api_service.dart';
import '../../services/offline_cache.dart';
import '../../theme/app_theme.dart';

/// What the guardian has filtered the alert list down to.
@immutable
class AlertFilter {
  const AlertFilter({
    this.severities = const {},
    this.app,
    this.sender,
    this.childId,
    this.unreadOnly = false,
    this.hideReviewed = false,
    this.categories = const {},
    this.status,
    this.query = '',
  });

  final Set<Severity> severities; // empty = all
  final String? app;
  final String? sender;
  final String? childId;
  final bool unreadOnly;
  final bool hideReviewed; // hide resolved / false positive

  /// Any of these categories (empty = all).
  final Set<String> categories;

  /// Only this review state (null = any).
  final AlertStatus? status;

  /// Free text: message, sender, app, child name or category (case-insensitive).
  final String query;

  bool get isEmpty =>
      severities.isEmpty &&
      app == null &&
      sender == null &&
      childId == null &&
      !unreadOnly &&
      !hideReviewed &&
      categories.isEmpty &&
      status == null &&
      query.trim().isEmpty;

  int get activeCount =>
      (severities.isEmpty ? 0 : 1) +
      (app == null ? 0 : 1) +
      (sender == null ? 0 : 1) +
      (childId == null ? 0 : 1) +
      (unreadOnly ? 1 : 0) +
      (hideReviewed ? 1 : 0) +
      (categories.isEmpty ? 0 : 1) +
      (status == null ? 0 : 1) +
      (query.trim().isEmpty ? 0 : 1);

  bool matches(Alert a) =>
      (severities.isEmpty || severities.contains(a.severity)) &&
      (app == null || a.sourceApp == app) &&
      (sender == null || a.sender == sender) &&
      (childId == null || a.childId == childId) &&
      (!unreadOnly || !a.isRead) &&
      (!hideReviewed || a.status == AlertStatus.open) &&
      (categories.isEmpty || a.categories.any(categories.contains)) &&
      (status == null || a.status == status) &&
      _matchesQuery(a);

  bool _matchesQuery(Alert a) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    bool has(String? v) => v != null && v.toLowerCase().contains(q);
    return has(a.messageText) ||
        has(a.sender) ||
        has(a.sourceApp) ||
        has(a.childName) ||
        a.categories.any((c) => has(c) || has(categoryName(c)));
  }

  // Sentinel lets copyWith set nullable fields back to null.
  static const _keep = Object();

  AlertFilter copyWith({
    Set<Severity>? severities,
    Object? app = _keep,
    Object? sender = _keep,
    Object? childId = _keep,
    bool? unreadOnly,
    bool? hideReviewed,
    Set<String>? categories,
    Object? status = _keep,
    String? query,
  }) =>
      AlertFilter(
        severities: severities ?? this.severities,
        app: identical(app, _keep) ? this.app : app as String?,
        sender: identical(sender, _keep) ? this.sender : sender as String?,
        childId: identical(childId, _keep) ? this.childId : childId as String?,
        unreadOnly: unreadOnly ?? this.unreadOnly,
        hideReviewed: hideReviewed ?? this.hideReviewed,
        categories: categories ?? this.categories,
        status: identical(status, _keep) ? this.status : status as AlertStatus?,
        query: query ?? this.query,
      );
}

/// Rolling 7-day numbers for the dashboard, computed from loaded alerts.
/// TODO(api): swap for a server-side GET /alerts/stats once the server pages
/// alerts, so totals don't depend on how many pages are loaded.
class WeeklyStats {
  WeeklyStats({
    required this.thisWeek,
    required this.lastWeek,
    required this.highThisWeek,
    required this.unread,
    required this.byCategory,
    required this.perDay,
    required this.topApp,
  });

  final int thisWeek;
  final int lastWeek;
  final int highThisWeek;
  final int unread;

  /// Category -> count over the last 7 days, largest first.
  final List<MapEntry<String, int>> byCategory;

  /// Oldest -> newest, 7 entries (today last).
  final List<int> perDay;
  final String? topApp;

  /// null when there is nothing to compare against.
  double? get changeVsLastWeek => lastWeek == 0 ? null : (thisWeek - lastWeek) / lastWeek;

  static WeeklyStats from(List<Alert> alerts, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final weekStart = today.subtract(const Duration(days: 6));
    final prevStart = weekStart.subtract(const Duration(days: 7));

    var thisWeek = 0, lastWeek = 0, high = 0, unread = 0;
    final cats = <String, int>{};
    final apps = <String, int>{};
    final perDay = List<int>.filled(7, 0);

    for (final a in alerts) {
      if (!a.isRead) unread++;
      if (a.isTest) continue; // "Test protection" alerts: visible, but not counted
      final t = a.timestamp;
      if (!t.isBefore(weekStart)) {
        thisWeek++;
        if (a.severity == Severity.high) high++;
        for (final c in a.categories) {
          cats[c] = (cats[c] ?? 0) + 1;
        }
        apps[a.sourceApp] = (apps[a.sourceApp] ?? 0) + 1;
        final day = DateTime(t.year, t.month, t.day).difference(weekStart).inDays;
        if (day >= 0 && day < 7) perDay[day]++;
      } else if (!t.isBefore(prevStart)) {
        lastWeek++;
      }
    }

    final byCat = cats.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final topApp = apps.isEmpty
        ? null
        : (apps.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;

    return WeeklyStats(
      thisWeek: thisWeek,
      lastWeek: lastWeek,
      highThisWeek: high,
      unread: unread,
      byCategory: byCat,
      perDay: perDay,
      topApp: topApp,
    );
  }
}

/// Holds the guardian's alerts, paging, filters and optimistic actions.
/// Shared by the dashboard and the alerts list so both stay in sync.
/// Same shape as ApiService.getAlerts (injectable for tests).
typedef AlertFetcher = Future<AlertPage> Function(
    {int limit, DateTime? before, DateTime? since});

Future<AlertPage> _apiFetch({int limit = 50, DateTime? before, DateTime? since}) =>
    ApiService.getAlerts(limit: limit, before: before, since: since);

class AlertsController extends ChangeNotifier {
  AlertsController({AlertFetcher? fetch}) : _fetch = fetch ?? _apiFetch;

  final AlertFetcher _fetch;

  static const pageSize = 50;
  static const _statsWindow = Duration(days: 14);

  /// The dashboard window (14 days) is loaded in pages of this size...
  static const windowPageSize = 200;

  /// ...up to this many alerts, a safety cap so a flood can't freeze the app.
  static const maxWindowAlerts = 2000;

  bool _windowCapped = false;

  /// The 14-day window had more alerts than [maxWindowAlerts]: the dashboard
  /// and weekly numbers count only the newest ones.
  bool get windowCapped => _windowCapped;

  final List<Alert> _alerts = [];
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasMore = false;
  bool _loadedOnce = false;
  ApiException? _error;
  AlertFilter _filter = const AlertFilter();
  WeeklyStats? _stats;
  DateTime? _offlineSavedAt;
  List<Alert> _lastBulkRead = const [];

  List<Alert> get all => List.unmodifiable(_alerts);
  List<Alert> get visible => _alerts.where(_filter.matches).toList(growable: false);
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  bool get hasMore => _hasMore;
  bool get loadedOnce => _loadedOnce;
  ApiException? get error => _error;
  AlertFilter get filter => _filter;
  WeeklyStats get stats => _stats ??= WeeklyStats.from(_alerts);
  int get unreadCount => _alerts.where((a) => !a.isRead).length;

  /// Showing the offline copy (no message text) saved at this time.
  DateTime? get offlineSavedAt => _offlineSavedAt;
  bool get showingCached => _offlineSavedAt != null;

  /// Distinct values for the filter sheet, most frequent first.
  List<String> get apps => _distinct((a) => a.sourceApp);
  List<String> get senders => _distinct((a) => a.sender);

  /// Categories seen in the loaded alerts, most frequent first.
  List<String> get categories {
    final counts = <String, int>{};
    for (final a in _alerts) {
      for (final c in a.categories) {
        counts[c] = (counts[c] ?? 0) + 1;
      }
    }
    final list = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return [for (final e in list) e.key];
  }

  /// Unread alerts in the current (filtered) view.
  int get visibleUnread => _alerts.where((a) => !a.isRead && _filter.matches(a)).length;

  /// Whether any test alert ("Test protection") has arrived.
  bool get hasTestAlert => _alerts.any((a) => a.isTest);

  List<String> _distinct(String? Function(Alert) key) {
    final counts = <String, int>{};
    for (final a in _alerts) {
      final k = key(a);
      if (k != null) counts[k] = (counts[k] ?? 0) + 1;
    }
    final list = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return [for (final e in list) e.key];
  }

  void setFilter(AlertFilter f) {
    _filter = f;
    notifyListeners();
  }

  void _changed() {
    _stats = null;
    notifyListeners();
  }

  bool _disposed = false;

  /// Tests only: show these alerts as if they had just been loaded.
  @visibleForTesting
  void debugSetAlerts(List<Alert> alerts, {bool hasMore = false}) {
    _alerts
      ..clear()
      ..addAll(alerts);
    _hasMore = hasMore;
    _loadedOnce = true;
    _error = null;
    _changed();
  }

  /// Requests still in flight when the guardian signs out finish after the
  /// home screen (and this controller) is gone: their updates are dropped.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Reloads from the first page. Also pulls enough pages to cover the
  /// 14 days the dashboard compares (bounded, and a no-op on the current
  /// server, which returns everything in one response).
  Future<void> refresh() async {
    if (_loading) return;
    _loading = true;
    _error = null;
    notifyListeners();
    // First load of this app run: paint the dashboard from the offline copy
    // (no message text) while the network answers.
    // The saved-copy read runs alongside the network request (it never
    // throws); whichever answers first is shown, the network always wins.
    final warm = _loadedOnce ? null : _warmStart();
    try {
      // Every alert of the last 14 days (the dashboard compares two weeks),
      // newest first, in pages, up to a safety cap.
      final horizon = DateTime.now().subtract(_statsWindow);
      var page = await _fetch(limit: windowPageSize, since: horizon);
      final fresh = <Alert>[...page.items];
      final known = fresh.map((a) => a.id).toSet();
      var capped = false;
      while (page.hasMore && fresh.isNotEmpty && fresh.last.timestamp.isAfter(horizon)) {
        if (fresh.length >= maxWindowAlerts) {
          capped = true;
          break;
        }
        page = await _fetch(limit: windowPageSize, since: horizon, before: fresh.last.timestamp);
        final added = page.items.where((a) => known.add(a.id)).toList();
        if (added.isEmpty) break; // the server ignored `before`
        fresh.addAll(added);
      }
      var more = true;
      if (!capped && fresh.length < pageSize) {
        // A quiet fortnight: also show some older alerts in the list.
        final older = await _fetch(
            limit: pageSize, before: fresh.isEmpty ? null : fresh.last.timestamp);
        fresh.addAll(older.items.where((a) => known.add(a.id)));
        more = older.hasMore;
      }
      _windowCapped = capped;
      _alerts
        ..clear()
        ..addAll(fresh);
      _hasMore = more;
      _warmSavedAt = null;
      _loadedOnce = true;
      _offlineSavedAt = null;
      OfflineCache.saveAlerts(fresh).ignore();
    } on ApiException catch (e) {
      _error = e;
      if (e.isNetwork && (!_loadedOnce || showingCached || _warmSavedAt != null)) {
        await _restoreOffline(e);
      } else if (_warmSavedAt != null) {
        _offlineSavedAt = _warmSavedAt; // server error: still the saved copy on screen
      }
      _warmSavedAt = null;
    } finally {
      if (warm != null) await warm;
      if (_warmSavedAt != null) {
        // The saved copy landed after a failed load: it is what stays on screen.
        _offlineSavedAt ??= _warmSavedAt;
        _warmSavedAt = null;
      }
      _loading = false;
      _changed();
    }
  }

  /// Set while the list shows the offline copy from start-up (cleared as soon
  /// as the network answers).
  DateTime? _warmSavedAt;

  /// The dashboard is showing the start-up copy while fresh data loads.
  bool get warmingUp => _warmSavedAt != null;

  Future<void> _warmStart() async {
    final cached = await OfflineCache.loadAlerts();
    if (cached == null || cached.alerts.isEmpty || _loadedOnce) return;
    _alerts
      ..clear()
      ..addAll(cached.alerts);
    _hasMore = false;
    _loadedOnce = true;
    _warmSavedAt = cached.savedAt;
    _changed();
  }

  /// No connection and nothing (fresh) on screen: show the offline copy, and
  /// say so in [error] (the alert list shows it as a banner with Retry).
  Future<void> _restoreOffline(ApiException cause) async {
    final cached = await OfflineCache.loadAlerts();
    if (cached == null) return;
    _alerts
      ..clear()
      ..addAll(cached.alerts);
    _hasMore = false;
    _loadedOnce = true;
    _offlineSavedAt = cached.savedAt;
    _error = ApiException(
      '${cause.message} Showing what was saved ${savedAgo(cached.savedAt)}; '
      'messages appear when you\'re back online.',
      kind: ApiErrorKind.network,
    );
  }

  Future<void> loadMore() async {
    if (_loading || _loadingMore || !_hasMore || _alerts.isEmpty) return;
    _loadingMore = true;
    notifyListeners();
    try {
      final page = await _fetch(limit: pageSize, before: _alerts.last.timestamp);
      final known = _alerts.map((a) => a.id).toSet();
      final added = page.items.where((a) => !known.contains(a.id)).toList();
      _alerts.addAll(added);
      // No new ids = the server ignored `before`; stop asking.
      _hasMore = page.hasMore && added.isNotEmpty;
    } on ApiException {
      // Keep what we have; the list footer offers a retry.
      _hasMore = true;
    } finally {
      _loadingMore = false;
      _changed();
    }
  }

  Alert? byId(String id) {
    for (final a in _alerts) {
      if (a.id == id) return a;
    }
    return null;
  }

  /// Marks every unread alert in the current view as read (optimistic, four
  /// requests at a time). Returns how many the server accepted; the others
  /// go back to unread.
  /// [limit]: only the newest this many of them (the list is newest first).
  Future<int> markAllRead({int? limit}) async {
    var targets = visible.where((a) => !a.isRead).toList();
    if (limit != null && limit < targets.length) targets = targets.take(limit).toList();
    _lastBulkRead = const [];
    if (targets.isEmpty) return 0;
    for (final a in targets) {
      a.isRead = true;
    }
    // The server has no bulk "read all": one request per alert, 4 at a time,
    // with progress for the screen.
    _bulkTotal = targets.length;
    _bulkDone = 0;
    _changed();
    var ok = 0;
    try {
      for (var i = 0; i < targets.length; i += 4) {
        final results = await Future.wait(targets.skip(i).take(4).map(_markOne));
        ok += results.where((r) => r).length;
        _bulkDone += results.length;
        notifyListeners();
      }
    } finally {
      _bulkTotal = 0;
      _bulkDone = 0;
    }
    _lastBulkRead = targets.where((a) => a.isRead).toList(growable: false);
    _changed();
    return ok;
  }

  int _bulkTotal = 0;
  int _bulkDone = 0;

  /// 0..1 while "Mark all read" is running, else null.
  double? get bulkProgress => _bulkTotal == 0 ? null : _bulkDone / _bulkTotal;

  /// Undo for the last [markAllRead]: those alerts become unread again (on
  /// the server too: status "new"). Returns how many were restored.
  Future<int> undoMarkAllRead() async {
    final targets = _lastBulkRead;
    _lastBulkRead = const [];
    if (targets.isEmpty) return 0;
    for (final a in targets) {
      a.isRead = false;
    }
    _changed();
    var ok = 0;
    for (var i = 0; i < targets.length; i += 4) {
      final results = await Future.wait(targets.skip(i).take(4).map(_unmarkOne));
      ok += results.where((r) => r).length;
    }
    if (ok < targets.length) _changed();
    return ok;
  }

  Future<bool> _unmarkOne(Alert a) async {
    try {
      await ApiService.markAlertUnread(a.id);
      return true;
    } on ApiException {
      a.isRead = true;
      return false;
    }
  }

  Future<bool> _markOne(Alert a) async {
    try {
      await ApiService.markAlertRead(a.id);
      return true;
    } on ApiException {
      a.isRead = false;
      return false;
    }
  }

  Future<void> markRead(Alert a) async {
    if (a.isRead) return;
    // Called from the alert screen's initState, i.e. while a route is being
    // built: notify on the next turn, not in the middle of that build.
    await Future<void>.delayed(Duration.zero);
    if (a.isRead || _disposed) return;
    a.isRead = true;
    _changed();
    try {
      await ApiService.markAlertRead(a.id);
    } on ApiException {
      a.isRead = false;
      _changed();
      rethrow;
    }
  }

  /// Optimistic. [note] is the guardian's own note (null = unchanged);
  /// [shareText] opts this one message into the retraining set.
  /// Returns whether the server stored the feedback.
  Future<bool> setStatus(Alert a, AlertStatus status, {String? note, bool shareText = false}) async {
    final before = a.status;
    final wasRead = a.isRead;
    final noteBefore = a.guardianNote;
    a.status = status;
    a.isRead = true;
    if (note != null) a.guardianNote = note.trim().isEmpty ? null : note.trim();
    _changed();
    try {
      final r = await ApiService.setAlertStatus(a.id, status, note: note, shareText: shareText);
      return r['feedback_recorded'] == true;
    } on ApiException {
      a.status = before;
      a.isRead = wasRead;
      a.guardianNote = noteBefore;
      _changed();
      rethrow;
    }
  }

  Future<void> delete(Alert a) async {
    final index = _alerts.indexOf(a);
    if (index < 0) return;
    _alerts.removeAt(index);
    _changed();
    try {
      await ApiService.deleteAlert(a.id);
    } on ApiException {
      _alerts.insert(index.clamp(0, _alerts.length), a);
      _changed();
      rethrow;
    }
  }
}
