import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_service.dart';
import '../config.dart';
import 'guardian_home.dart';
import 'child_home.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey   = GlobalKey<FormState>();
  final _firstCtrl = TextEditingController();
  final _lastCtrl  = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl  = TextEditingController();
  final _idCtrl    = TextEditingController();

  String  _role    = 'guardian';
  bool    _loading = false;
  String? _error;

  @override
  void dispose() {
    _firstCtrl.dispose(); _lastCtrl.dispose(); _emailCtrl.dispose();
    _passCtrl.dispose();  _idCtrl.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _loading = true; _error = null; });
    try {
      final data = await ApiService.register(
        email:     _emailCtrl.text.trim(),
        password:  _passCtrl.text,
        role:      _role,
        firstName: _firstCtrl.text.trim(),
        lastName:  _lastCtrl.text.trim(),
        idNumber:  _idCtrl.text.trim(),
      );
      if (!mounted) return;

      if (data.containsKey('access_token')) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('role',    data['role']);
        await prefs.setString('user_id', data['user_id']);
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => data['role'] == 'guardian' ? const GuardianHome() : const ChildHome(),
          ),
        );
      } else {
        setState(() { _error = data['detail'] ?? 'Registration failed'; });
      }
    } catch (_) {
      setState(() { _error = 'Connection error — is the server running?'; });
    } finally {
      if (mounted) setState(() { _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (kDevMode)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      border: Border.all(color: Colors.orange.shade200),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.developer_mode, size: 16, color: Colors.orange),
                        SizedBox(width: 8),
                        Text(
                          'DEV MODE — ID verification is relaxed',
                          style: TextStyle(fontSize: 12, color: Colors.orange),
                        ),
                      ],
                    ),
                  ),

                // Role selector
                const Text('I am a:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _roleCard('guardian', 'Guardian', 'Parent / caregiver', Icons.shield_outlined)),
                    const SizedBox(width: 12),
                    Expanded(child: _roleCard('child', 'Child', 'Being monitored', Icons.child_care)),
                  ],
                ),
                const SizedBox(height: 20),

                // Name fields
                Row(
                  children: [
                    Expanded(child: _field(_firstCtrl, 'First Name', icon: Icons.person)),
                    const SizedBox(width: 12),
                    Expanded(child: _field(_lastCtrl, 'Last Name', icon: Icons.person_outline)),
                  ],
                ),
                const SizedBox(height: 14),
                _field(_emailCtrl, 'Email', icon: Icons.email, type: TextInputType.emailAddress),
                const SizedBox(height: 14),
                _field(_passCtrl, 'Password', icon: Icons.lock, obscure: true),
                const SizedBox(height: 14),
                _field(
                  _idCtrl,
                  _role == 'guardian' ? 'Your National ID Number' : 'Your ID Number',
                  icon: Icons.badge,
                  type: TextInputType.number,
                  hint: _role == 'guardian'
                      ? 'Used to verify your identity as a guardian'
                      : 'Must match what your guardian registered for you',
                ),

                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(_error!, style: const TextStyle(color: Colors.red)),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _loading ? null : _register,
                  style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                  child: _loading
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Create Account', style: TextStyle(fontSize: 16)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController ctrl,
    String label, {
    IconData? icon,
    bool obscure = false,
    TextInputType type = TextInputType.text,
    String? hint,
  }) {
    return TextFormField(
      controller: ctrl,
      obscureText: obscure,
      keyboardType: type,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 11),
        border: const OutlineInputBorder(),
        prefixIcon: icon != null ? Icon(icon) : null,
      ),
      validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
    );
  }

  Widget _roleCard(String value, String title, String subtitle, IconData icon) {
    final selected = _role == value;
    return GestureDetector(
      onTap: () => setState(() => _role = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? Colors.indigo.shade50 : Colors.grey.shade100,
          border: Border.all(
            color: selected ? Colors.indigo : Colors.grey.shade300,
            width: selected ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icon, color: selected ? Colors.indigo : Colors.grey, size: 28),
            const SizedBox(height: 4),
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: selected ? Colors.indigo : Colors.black87,
              ),
            ),
            Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.grey), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
