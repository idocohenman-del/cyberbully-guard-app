import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_service.dart';
import 'alert_detail_screen.dart';
import 'login_screen.dart';

class GuardianHome extends StatefulWidget {
  const GuardianHome({super.key});

  @override
  State<GuardianHome> createState() => _GuardianHomeState();
}

class _GuardianHomeState extends State<GuardianHome> with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  List<dynamic> _alerts             = [];
  List<dynamic> _linkedChildren     = [];
  List<dynamic> _registeredChildren = [];
  String?       _inviteCode;
  bool          _loading = true;
  String?       _error;

  StreamSubscription<RemoteMessage>? _fcmSub;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _tabs.addListener(() => setState(() {}));
    _requestNotificationPermission();
    _loadData();
    _fcmSub = FirebaseMessaging.onMessage.listen((_) => _loadData());
  }

  @override
  void dispose() {
    _tabs.dispose();
    _fcmSub?.cancel();
    super.dispose();
  }

  Future<void> _requestNotificationPermission() async {
    await FirebaseMessaging.instance.requestPermission();
  }

  Future<void> _loadData() async {
    setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait([
        ApiService.createFamily(),
        ApiService.getAlerts(),
        ApiService.getFamily().catchError((_) => <String, dynamic>{}),
        ApiService.getRegisteredChildren(),
      ]);
      if (!mounted) return;
      final family   = results[0] as Map<String, dynamic>;
      final alerts   = results[1] as List;
      final members  = results[2] as Map<String, dynamic>;
      final regKids  = results[3] as List;
      setState(() {
        _inviteCode          = family['invite_code'] as String?;
        _alerts              = alerts;
        _linkedChildren      = (members['children'] as List?) ?? [];
        _registeredChildren  = regKids;
        _loading             = false;
      });
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    ApiService.clearToken();
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  int get _unreadCount => _alerts.where((a) => !(a['is_read'] as bool? ?? false)).length;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        title: const Text('Guardian Dashboard'),
        actions: [
          IconButton(icon: const Icon(Icons.logout), onPressed: _logout, tooltip: 'Logout'),
        ],
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.indigo.shade200,
          tabs: [
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.warning_amber_rounded, size: 18),
                  const SizedBox(width: 6),
                  const Text('Alerts'),
                  if (_unreadCount > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text('$_unreadCount', style: const TextStyle(fontSize: 11, color: Colors.white)),
                    ),
                  ],
                ],
              ),
            ),
            const Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.people_outline, size: 18),
                  SizedBox(width: 6),
                  Text('Children'),
                ],
              ),
            ),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _buildError()
              : TabBarView(
                  controller: _tabs,
                  children: [
                    _buildAlertsTab(),
                    _buildChildrenTab(),
                  ],
                ),
      floatingActionButton: (!_loading && _error == null && _tabs.index == 1)
          ? FloatingActionButton.extended(
              onPressed: _showAddChildDialog,
              icon: const Icon(Icons.person_add),
              label: const Text('Add Child Profile'),
              backgroundColor: Colors.indigo,
              foregroundColor: Colors.white,
            )
          : null,
    );
  }

  // ─── Alerts Tab ─────────────────────────────────────────────────────────────

  Widget _buildAlertsTab() {
    return RefreshIndicator(
      onRefresh: _loadData,
      child: _alerts.isEmpty
          ? _buildEmptyAlerts()
          : ListView.builder(
              padding: const EdgeInsets.only(top: 8, bottom: 80),
              itemCount: _alerts.length,
              itemBuilder: (_, i) => _buildAlertTile(_alerts[i] as Map<String, dynamic>),
            ),
    );
  }

  Widget _buildEmptyAlerts() {
    return ListView(
      children: const [
        SizedBox(height: 80),
        Icon(Icons.shield_outlined, size: 72, color: Colors.green),
        SizedBox(height: 16),
        Text(
          'No bullying detected',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.green),
        ),
        SizedBox(height: 8),
        Text(
          'Your children are safe.\nPull down to refresh.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey),
        ),
      ],
    );
  }

  Widget _buildAlertTile(Map<String, dynamic> alert) {
    final prob       = (alert['prob_bully'] as num).toDouble();
    final probPct    = (prob * 100).toStringAsFixed(0);
    final isRead     = alert['is_read'] as bool? ?? false;
    final childName  = alert['child_first_name'] as String? ?? 'Child';
    final sourceApp  = alert['source_app'] as String? ?? 'Unknown app';
    final message    = alert['message_text'] as String? ?? '';
    final timeRaw    = DateTime.tryParse(alert['timestamp'] as String? ?? '');
    final timeStr    = timeRaw != null ? DateFormat('MMM d, HH:mm').format(timeRaw.toLocal()) : '';

    final severity   = (alert['severity'] as num?)?.toInt() ?? 2;
    final repeated   = alert['repeated'] == true;
    final cats       = ((alert['categories'] as List?) ?? const []).cast<String>();
    const catNames   = {
      'insult': 'Insult', 'exclusion': 'Exclusion', 'threat': 'Threat',
      'sexual': 'Sexual harassment', 'self_harm': 'Self-harm pressure',
      'identity_hate': 'Hate speech', 'bullying': 'Bullying',
    };
    final catLabel   = cats.isEmpty ? 'Bullying' : (catNames[cats.first] ?? cats.first);
    final sevLabel   = severity >= 3 ? 'High' : severity == 2 ? 'Medium' : 'Low';
    final Color confColor = severity >= 3 ? Colors.red : severity == 2 ? Colors.orange : Colors.amber;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Material(
        color: isRead ? Colors.white : Colors.red.shade50,
        elevation: isRead ? 1 : 2,
        borderRadius: BorderRadius.circular(12),
        shadowColor: Colors.black26,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => AlertDetailScreen(alert: alert)),
            );
            _loadData();
          },
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Left accent bar
                Container(
                  width: 5,
                  decoration: BoxDecoration(
                    color: confColor,
                    borderRadius: const BorderRadius.only(
                      topLeft:     Radius.circular(12),
                      bottomLeft:  Radius.circular(12),
                    ),
                  ),
                ),
                // Content
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Confidence badge
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: confColor.withAlpha(25),
                            shape: BoxShape.circle,
                            border: Border.all(color: confColor.withAlpha(80)),
                          ),
                          child: Center(
                            child: Text(
                              '$probPct%',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: confColor,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.indigo.shade50,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      childName,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.indigo.shade700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      '$sourceApp · $timeStr',
                                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Icon(Icons.circle, size: 8, color: confColor),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      '$sevLabel · $catLabel',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: confColor),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (repeated) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: Colors.red.shade100,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        'repeated',
                                        style: TextStyle(fontSize: 10, color: Colors.red.shade800),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                message,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: isRead ? Colors.grey.shade600 : Colors.black87,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        if (!isRead)
                          const Icon(Icons.circle, color: Colors.red, size: 9)
                        else
                          Icon(Icons.check_circle_outline, color: Colors.grey.shade400, size: 18),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─── Children Tab ────────────────────────────────────────────────────────────

  Widget _buildChildrenTab() {
    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 100),
        children: [
          _buildInviteCard(),
          if (_linkedChildren.isNotEmpty) ...[
            _sectionHeader('Linked Children', Icons.link, Colors.teal),
            ..._linkedChildren.map(_buildLinkedChildTile),
          ],
          if (_registeredChildren.isNotEmpty) ...[
            _sectionHeader('Registered Profiles', Icons.person_search, Colors.indigo),
            ..._registeredChildren.map(_buildRegisteredChildTile),
          ],
          if (_linkedChildren.isEmpty && _registeredChildren.isEmpty)
            _buildEmptyChildren(),
        ],
      ),
    );
  }

  Widget _buildInviteCard() {
    if (_inviteCode == null) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.all(16),
      color: Colors.indigo.shade50,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.share, color: Colors.indigo, size: 18),
                SizedBox(width: 6),
                Text('Invite Code', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.indigo)),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  _inviteCode!,
                  style: const TextStyle(fontSize: 26, letterSpacing: 6, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.copy, color: Colors.indigo),
                  tooltip: 'Copy code',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _inviteCode!));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Invite code copied'), duration: Duration(seconds: 2)),
                    );
                  },
                ),
              ],
            ),
            const Text(
              'Share this code with your child to link their device.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(String title, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(title, style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildLinkedChildTile(dynamic child) {
    final c         = child as Map<String, dynamic>;
    final firstName = c['first_name'] as String? ?? 'Unknown';
    final lastName  = c['last_name']  as String? ?? '';
    final email     = c['email']      as String? ?? '';
    final childId   = c['id']         as String;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Colors.teal.shade100,
          child: Text(
            firstName.isNotEmpty ? firstName[0].toUpperCase() : '?',
            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal),
          ),
        ),
        title: Text('$firstName $lastName'.trim(), style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(email, style: const TextStyle(fontSize: 12)),
        trailing: IconButton(
          icon: const Icon(Icons.person_remove_outlined, color: Colors.red),
          tooltip: 'Remove child',
          onPressed: () => _confirmRemoveChild(childId, firstName),
        ),
      ),
    );
  }

  Widget _buildRegisteredChildTile(dynamic rc) {
    final c         = rc as Map<String, dynamic>;
    final firstName = c['first_name'] as String? ?? '';
    final lastName  = c['last_name']  as String? ?? '';
    final idNum     = c['id_number']  as String? ?? '';
    final linked    = c['linked']     as bool? ?? false;
    final rcId      = c['id']         as String;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: linked ? Colors.green.shade100 : Colors.orange.shade100,
          child: Icon(
            linked ? Icons.check_circle : Icons.hourglass_top,
            color: linked ? Colors.green : Colors.orange,
            size: 20,
          ),
        ),
        title: Text('$firstName $lastName'.trim(), style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          linked ? 'Joined ✓' : 'Waiting to join  ·  ID: $idNum',
          style: TextStyle(fontSize: 12, color: linked ? Colors.green : Colors.orange),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline, color: Colors.grey),
          tooltip: 'Remove profile',
          onPressed: () => _removeRegisteredChild(rcId),
        ),
      ),
    );
  }

  Widget _buildEmptyChildren() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          Icon(Icons.people_outline, size: 64, color: Colors.grey),
          SizedBox(height: 12),
          Text(
            'No children yet',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.grey),
          ),
          SizedBox(height: 8),
          Text(
            'Tap "+ Add Child Profile" to register\nyour child, then share the invite code.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  // ─── Actions ─────────────────────────────────────────────────────────────────

  Future<void> _confirmRemoveChild(String childId, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Child'),
        content: Text('Remove $name from your family? They will need to re-join with the invite code.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ApiService.removeChild(childId);
      _loadData();
    }
  }

  Future<void> _removeRegisteredChild(String rcId) async {
    await ApiService.removeRegisteredChild(rcId);
    _loadData();
  }

  Future<void> _showAddChildDialog() async {
    final firstCtrl = TextEditingController();
    final lastCtrl  = TextEditingController();
    final idCtrl    = TextEditingController();
    final formKey   = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.person_add, color: Colors.indigo),
            SizedBox(width: 8),
            Text('Register Child Profile'),
          ],
        ),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Enter your child\'s details. They must match what the child provides when registering.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: firstCtrl,
                decoration: const InputDecoration(labelText: 'First Name', border: OutlineInputBorder()),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: lastCtrl,
                decoration: const InputDecoration(labelText: 'Last Name', border: OutlineInputBorder()),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: idCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: "Child's ID Number",
                  border: OutlineInputBorder(),
                ),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(ctx);
              try {
                await ApiService.addRegisteredChild(
                  firstName: firstCtrl.text.trim(),
                  lastName:  lastCtrl.text.trim(),
                  idNumber:  idCtrl.text.trim(),
                );
                _loadData();
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error: $e')),
                  );
                }
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 48, color: Colors.red),
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: Colors.red), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(onPressed: _loadData, child: const Text('Retry')),
        ],
      ),
    );
  }
}
