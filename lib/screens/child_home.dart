import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../notification_handler.dart';
import '../services/api_service.dart';
import 'login_screen.dart';

class ChildHome extends StatefulWidget {
  const ChildHome({super.key});

  @override
  State<ChildHome> createState() => _ChildHomeState();
}

class _ChildHomeState extends State<ChildHome>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static const _channel = MethodChannel('com.cyberbullyguard/notifications');

  final _inviteCtrl = TextEditingController();
  bool    _linked        = false;
  bool    _joining       = false;
  bool    _hasPermission = false;
  String? _familyId;
  String? _error;
  int     _detectedCount = 0;
  StreamSubscription<void>? _bullySub;

  late final AnimationController _pulseCtrl;
  late final Animation<double>   _pulseAnim;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.93, end: 1.07).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );
    _bullySub = NotificationHandler.onBullyDetected.listen((_) {
      if (mounted) setState(() => _detectedCount++);
    });
    _checkLinked();
    _checkPermission();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _bullySub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkPermission();
  }

  Future<void> _checkPermission() async {
    final granted = await _channel.invokeMethod<bool>('checkPermission') ?? false;
    if (mounted) setState(() => _hasPermission = granted);
    if (granted) await _channel.invokeMethod('startMonitoring');
  }

  Future<void> _checkLinked() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('family_id');
    if (cached != null && mounted) {
      setState(() { _linked = true; _familyId = cached; });
    }
    try {
      final status = await ApiService.getChildStatus();
      if (status != null && mounted) {
        final fid = status['family_id'] as String;
        await prefs.setString('family_id', fid);
        setState(() { _linked = true; _familyId = fid; });
      }
    } catch (_) {}
  }

  Future<void> _join() async {
    setState(() { _joining = true; _error = null; });
    try {
      final data  = await ApiService.joinFamily(_inviteCtrl.text.trim().toUpperCase());
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('family_id', data['family_id'] as String);
      if (mounted) setState(() { _linked = true; _familyId = data['family_id'] as String; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); });
    } finally {
      if (mounted) setState(() { _joining = false; });
    }
  }

  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    ApiService.clearToken();
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          // ── Teal gradient header ──────────────────────────────────────
          Container(
            padding: EdgeInsets.only(
              top: MediaQuery.of(context).padding.top + 12,
              left: 20,
              right: 4,
              bottom: 16,
            ),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF00897B), Color(0xFF004D40)],
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.shield, color: Colors.white, size: 22),
                const SizedBox(width: 10),
                const Text(
                  'Child Monitor',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.logout, color: Colors.white),
                  onPressed: _logout,
                  tooltip: 'Logout',
                ),
              ],
            ),
          ),

          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: _linked ? _buildMonitoring() : _buildJoinFamily(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMonitoring() {
    final activeColor = _hasPermission ? Colors.teal : Colors.orange;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Pulsing icon
        Center(
          child: AnimatedBuilder(
            animation: _pulseAnim,
            builder: (_, child) => Transform.scale(
              scale: _hasPermission ? _pulseAnim.value : 1.0,
              child: child,
            ),
            child: Container(
              width: 128,
              height: 128,
              decoration: BoxDecoration(
                color: activeColor.withAlpha(25),
                shape: BoxShape.circle,
                border: Border.all(color: activeColor.withAlpha(70), width: 2),
              ),
              child: Icon(Icons.security, size: 66, color: activeColor),
            ),
          ),
        ),
        const SizedBox(height: 26),

        Text(
          _hasPermission ? 'Monitoring Active' : 'Permission Required',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: activeColor,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _hasPermission
              ? 'Your guardian will be notified if cyberbullying is detected.'
              : 'Grant notification access so the app can monitor messages.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 30),

        if (!_hasPermission)
          FilledButton.icon(
            onPressed: () => _channel.invokeMethod('openSettings'),
            icon: const Icon(Icons.settings),
            label: const Text('Enable Notification Access'),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.orange,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),

        if (_hasPermission) ...[
          _StatusCard(
            icon: Icons.link,
            color: Colors.teal,
            label: 'Linked to family',
            trailing: Text(
              (_familyId ?? '').length > 8
                  ? '${(_familyId ?? '').substring(0, 8)}…'
                  : (_familyId ?? ''),
              style: TextStyle(fontSize: 12, color: Colors.teal.shade700),
            ),
          ),
          if (_detectedCount > 0) ...[
            const SizedBox(height: 12),
            _StatusCard(
              icon: Icons.warning_amber_rounded,
              color: Colors.red,
              label: '$_detectedCount bullying message${_detectedCount > 1 ? 's' : ''} reported',
              bold: true,
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildJoinFamily() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Colors.teal.shade50,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.teal.shade100, width: 2),
            ),
            child: const Icon(Icons.link, size: 54, color: Colors.teal),
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Link to Guardian',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(
          'Ask your guardian for the invite code from their app.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 32),
        TextField(
          controller: _inviteCtrl,
          decoration: InputDecoration(
            labelText: 'Invite Code',
            hintText: 'e.g. AB12CD34',
            prefixIcon: const Icon(Icons.vpn_key_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          textCapitalization: TextCapitalization.characters,
          onSubmitted: (_) => _join(),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 13)),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _joining ? null : _join,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.teal,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: _joining
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Text('Join Family', style: TextStyle(fontSize: 16)),
        ),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  final IconData icon;
  final Color    color;
  final String   label;
  final Widget?  trailing;
  final bool     bold;

  const _StatusCard({
    required this.icon,
    required this.color,
    required this.label,
    this.trailing,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withAlpha(60)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontWeight: bold ? FontWeight.bold : FontWeight.w600,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
