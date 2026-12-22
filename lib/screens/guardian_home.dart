import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import '../models/alert.dart';
import '../services/api_service.dart';
import '../services/family_snapshot.dart';
import '../services/push_routes.dart';
import '../services/server_features.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'alert_detail_screen.dart';
import 'guardian/alerts_controller.dart';
import 'guardian/alerts_tab.dart';
import 'guardian/app_toggles_card.dart';
import 'guardian/checkins_screen.dart';
import 'guardian/children_tab.dart';
import 'guardian/dashboard_extras.dart';
import 'guardian/guardian_reminders_card.dart';
import 'guardian/offline_banner.dart';
import 'guardian/protection_timeline_screen.dart';
import 'guardian/dashboard_tab.dart';
import 'guardian/reports_screen.dart';
import 'guardian/weekly_summary_entry.dart';
import 'settings_screen.dart';

class GuardianHome extends StatefulWidget {
  const GuardianHome({super.key});

  @override
  State<GuardianHome> createState() => _GuardianHomeState();
}

class _GuardianHomeState extends State<GuardianHome>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final _alerts = AlertsController();
  int _tab = 0;

  /// Quick fade-through when switching tabs (IndexedStack keeps their state).
  late final AnimationController _tabFade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: 1,
  );
  int _prevTab = 0;

  void _selectTab(int i) {
    if (i == _tab) return;
    selectFeedback();
    _prevTab = _tab;
    setState(() => _tab = i);
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _tabFade.value = 1;
    } else {
      _tabFade.forward(from: 0);
    }
  }

  String? _inviteCode;
  List<ChildSummary> _linked = const [];
  List<Map<String, dynamic>> _registered = const [];
  bool _familyLoading = true;
  String? _familyError;
  DateTime _lastRefresh = DateTime.fromMillisecondsSinceEpoch(0);

  StreamSubscription<RemoteMessage>? _fcmSub;
  StreamSubscription<RemoteMessage>? _openSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshAll();
    try {
      _listenToPushes();
    } catch (_) {
      // Firebase isn't initialised (widget tests): the screen works without pushes.
    }
  }

  void _listenToPushes() {
    FirebaseMessaging.instance.requestPermission();
    // A push arrived while the app is open: refresh instead of polling.
    _fcmSub = FirebaseMessaging.onMessage.listen((m) {
      _alerts.refresh();
      if (protectionChildFromPush(m.data) != null) _loadFamily(); // phone health changed
    });
    // Guardian tapped a push: open that alert (new servers send its id),
    // otherwise show the alert list.
    _openSub = FirebaseMessaging.onMessageOpenedApp.listen(_openFromPush);
    // The push that launched the app: handle it once per app run. After a
    // sign-out and sign-in this screen is built again and must not reopen it.
    if (!_initialPushHandled) {
      _initialPushHandled = true;
      FirebaseMessaging.instance.getInitialMessage().then((m) {
        if (m != null && mounted) _openFromPush(m);
      }, onError: (Object _) {});
    }
  }

  static bool _initialPushHandled = false;

  Future<void> _openFromPush(RemoteMessage m) async {
    if (!mounted) return;
    final child = protectionChildFromPush(m.data);
    if (child != null) {
      unawaited(_loadFamily());
      await Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => ProtectionTimelineScreen(childId: child, childName: _names[child])));
      return;
    }
    setState(() => _tab = 1);
    final refreshing = _alerts.refresh();
    final id = alertIdFromPush(m.data);
    if (id == null) return;
    Alert? a = _alerts.byId(id);
    if (a == null) {
      try {
        a = await ApiService.getAlert(id);
      } on ApiException {
        await refreshing; // offline or gone: the list (or its banner) explains
        a = _alerts.byId(id);
      }
    }
    if (a != null && mounted) await _openAlert(_alerts.byId(a.id) ?? a);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _fcmSub?.cancel();
    _openSub?.cancel();
    _tabFade.dispose();
    _alerts.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back to the app after a while: refresh once (no timers).
    if (state == AppLifecycleState.resumed &&
        DateTime.now().difference(_lastRefresh) > const Duration(minutes: 2)) {
      _refreshAll();
    }
  }

  Future<void> _refreshAll() async {
    _lastRefresh = DateTime.now();
    await Future.wait([_alerts.refresh(), _loadFamily()]);
  }

  void _applySnapshot(FamilySnapshot snap) {
    _inviteCode = snap.inviteCode;
    _linked = snap.children.map(ChildSummary.fromJson).toList();
    _registered = snap.registered;
  }

  Future<void> _loadFamily() async {
    if (!mounted) return;
    setState(() {
      _familyLoading = true;
      _familyError = null;
    });
    // Online: create-if-needed + members + registered children (and saves an
    // offline copy). Offline: that copy, so the app still opens. Started first,
    // so the saved-copy read below runs alongside it.
    var netDone = false;
    final net = FamilySnapshot.loadResult().whenComplete(() => netDone = true);
    // First load of this app run: paint the Children tab from the saved copy
    // while the network answers (names, invite code, protection state only).
    if (_inviteCode == null) {
      final warm = await FamilySnapshot.cached();
      if (warm != null && mounted && _inviteCode == null && !netDone) {
        FamilySnapshot.updating.value = true;
        setState(() => _applySnapshot(warm));
      }
    }
    try {
      final (snap, error) = await net;
      if (!mounted) return;
      if (snap != null) {
        setState(() => _applySnapshot(snap));
      } else if (error != null) {
        setState(() => _familyError = error.message);
      }
    } finally {
      FamilySnapshot.updating.value = false;
      if (mounted) setState(() => _familyLoading = false);
    }
  }

  Future<void> _openAlert(Alert a) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AlertDetailScreen(alert: a, controller: _alerts)),
    );
  }

  void _showAlerts(AlertFilter f) {
    _alerts.setFilter(f);
    _selectTab(1);
  }

  Future<void> _addChild() async {
    if (await showAddChildDialog(context)) await _loadFamily();
  }

  Map<String, String> get _names =>
      {for (final c in _linked) c.id: c.name.isEmpty ? 'Child' : c.name.split(' ').first};

  void _openReports(int tab) => Navigator.push(
      context, MaterialPageRoute(builder: (_) => ReportsScreen(children: _names, initialTab: tab)));

  void _openCheckins() => Navigator.push(
      context, MaterialPageRoute(builder: (_) => CheckinsScreen(children: _names)));

  Future<void> _rotateInvite() async {
    try {
      final code = await ApiService.rotateInviteCode();
      if (mounted) setState(() => _inviteCode = code);
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    }
  }

  static const _titles = ['Overview', 'Alerts', 'Children'];

  /// Material fade-through between tabs: the old tab fades out quickly, then
  /// the new one fades in with a slight scale-up. IndexedStack keeps every
  /// tab's state; only which one is painted changes.
  Widget _fadeThrough(List<Widget> tabs) => AnimatedBuilder(
        animation: _tabFade,
        builder: (context, _) {
          const split = 0.35;
          final t = _tabFade.value;
          final outgoing = t < split && _prevTab != _tab;
          final double opacity;
          final double scale;
          if (outgoing) {
            opacity = 1 - Curves.easeIn.transform(t / split);
            scale = 1;
          } else {
            final e = Curves.easeOutCubic.transform(((t - split) / (1 - split)).clamp(0.0, 1.0));
            opacity = e;
            scale = 0.97 + 0.03 * e;
          }
          return Opacity(
            opacity: opacity,
            child: Transform.scale(
              scale: scale,
              child: IndexedStack(index: outgoing ? _prevTab : _tab, children: tabs),
            ),
          );
        },
      );

  /// Tablets and landscape: a NavigationRail on the side instead of the
  /// bottom bar.
  static bool _isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 840;

  Widget _withRail(BuildContext context, Widget body) {
    final content = ReadableWidth(maxWidth: 720, child: body);
    if (!_isWide(context)) return content;
    return Row(
      children: [
        ListenableBuilder(
          listenable: _alerts,
          builder: (context, _) {
            final unread = _alerts.unreadCount;
            Widget bell(IconData icon) => Badge(
                  isLabelVisible: unread > 0,
                  label: Text(unread > 99 ? '99+' : '$unread'),
                  child: Icon(icon),
                );
            return NavigationRail(
              selectedIndex: _tab,
              onDestinationSelected: _selectTab,
              labelType: NavigationRailLabelType.all,
              groupAlignment: -0.85,
              destinations: [
                const NavigationRailDestination(
                  icon: Icon(Icons.space_dashboard_outlined),
                  selectedIcon: Icon(Icons.space_dashboard_rounded),
                  label: Text('Overview'),
                ),
                NavigationRailDestination(
                  icon: bell(Icons.notifications_outlined),
                  selectedIcon: bell(Icons.notifications_rounded),
                  label: const Text('Alerts'),
                ),
                const NavigationRailDestination(
                  icon: Icon(Icons.people_outline),
                  selectedIcon: Icon(Icons.people_alt_rounded),
                  label: Text('Children'),
                ),
              ],
            );
          },
        ),
        VerticalDivider(width: 1, thickness: 1, color: context.brand.hairline),
        Expanded(child: content),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final names = {for (final c in _linked) c.id: c.name.isEmpty ? 'Child' : c.name};

    return Scaffold(
      appBar: AppBar(
        // Thin line while the dashboard shows the saved copy and fresh data loads.
        bottom: UpdatingBar(
            listenable: Listenable.merge([_alerts, FamilySnapshot.updating]),
            isActive: () => _alerts.warmingUp || FamilySnapshot.updating.value),
        title: AnimatedSwitcher(
          duration: Motion.of(context, const Duration(milliseconds: 200)),
          child: Text(_titles[_tab], key: ValueKey<int>(_tab)),
        ),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: _withRail(context, _fadeThrough([
          HeroMode(
            enabled: _tab == 0,
            child: DashboardTab(
            controller: _alerts,
            children: _linked,
            onAddChild: _addChild,
            familyReady: _inviteCode != null || !_familyLoading, // loaded once
            onOpenAlert: _openAlert,
            onShowAlerts: _showAlerts,
            onShowChildren: () => _selectTab(2),
            onOpenReports: (ServerFeatures.has(ServerFeatures.wellbeing) ||
                    ServerFeatures.has(ServerFeatures.insights))
                ? _openReports
                : null,
            onOpenCheckins: ServerFeatures.has(ServerFeatures.checkins) ? _openCheckins : null,
            header: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [OfflineBanner(controller: _alerts), GuardianRemindersCard(controller: _alerts, linked: _linked, onOpenCheckins: ServerFeatures.has(ServerFeatures.checkins) ? _openCheckins : null), const AppTogglesCard(), WeeklySummaryEntry(controller: _alerts, onOpenReports: (ServerFeatures.has(ServerFeatures.wellbeing) || ServerFeatures.has(ServerFeatures.insights)) ? _openReports : null), DashboardExtras(
              controller: _alerts,
              inviteCode: _inviteCode,
              linked: _linked,
              registeredCount: _registered.length,
              familyLoading: _familyLoading,
              onAddChild: _addChild,
              onShowChildren: () => _selectTab(2),
              onOpenReports: ServerFeatures.has(ServerFeatures.wellbeing) ? _openReports : null,
              names: _names,
            )]),
          ),
          ),
          HeroMode(
            enabled: _tab == 1,
            child: AlertsTab(controller: _alerts, onOpen: _openAlert, children: names),
          ),
          ChildrenTab(
            inviteCode: _inviteCode,
            linked: _linked,
            registered: _registered,
            loading: _familyLoading,
            error: _familyError,
            onRefresh: _loadFamily,
            onCheckin: ServerFeatures.has(ServerFeatures.checkins)
                ? (id) => showSendCheckinSheet(context, children: _names, childId: id)
                : null,
            onRotateInvite: ServerFeatures.has('POST /family/invite/rotate') ? _rotateInvite : null,
          ),
      ])),
      floatingActionButton: AnimatedScale(
        scale: _tab == 2 ? 1 : 0,
        duration: Motion.of(context, const Duration(milliseconds: 200)),
        curve: Curves.easeOutCubic,
        child: _tab == 2
            ? FloatingActionButton.extended(
                onPressed: () {
                  tapFeedback();
                  _addChild();
                },
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: const Text('Add child'),
              )
            : const SizedBox.shrink(),
      ),
      bottomNavigationBar: _isWide(context)
          ? null
          : ListenableBuilder(
        listenable: _alerts,
        builder: (context, _) {
          final unread = _alerts.unreadCount;
          return NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: _selectTab,
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.space_dashboard_outlined),
                selectedIcon: Icon(Icons.space_dashboard_rounded),
                label: 'Overview',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text(unread > 99 ? '99+' : '$unread'),
                  child: const Icon(Icons.notifications_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text(unread > 99 ? '99+' : '$unread'),
                  child: const Icon(Icons.notifications_rounded),
                ),
                label: 'Alerts',
                tooltip: unread > 0 ? 'Alerts, $unread unread' : 'Alerts',
              ),
              const NavigationDestination(
                icon: Icon(Icons.people_outline),
                selectedIcon: Icon(Icons.people_alt_rounded),
                label: 'Children',
              ),
            ],
          );
        },
      ),
    );
  }
}
