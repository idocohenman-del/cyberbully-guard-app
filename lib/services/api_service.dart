import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config.dart';

class ApiService {
  static String? _token;
  static String? _childToken; // persists across guardian logins — never cleared

  static Future<void> _loadToken() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString('token');
  }

  static Future<void> _saveToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('token', token);
    _token = token;
  }

  static Future<void> clearToken() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    _token = null;
  }

  static Map<String, String> get _authHeaders => {
        'Content-Type': 'application/json',
        if (_token != null) 'Authorization': 'Bearer $_token',
      };

  static Future<Map<String, dynamic>> register({
    required String email,
    required String password,
    required String role,
    required String firstName,
    required String lastName,
    required String idNumber,
  }) async {
    final res = await http.post(
      Uri.parse('$kBaseUrl/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email':      email,
        'password':   password,
        'role':       role,
        'first_name': firstName,
        'last_name':  lastName,
        'id_number':  idNumber,
      }),
    );
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode == 201) {
      await _saveToken(data['access_token'] as String);
      if (data['role'] == 'child') {
        _childToken = data['access_token'] as String;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('child_token', _childToken!);
      }
    }
    return data;
  }

  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final res = await http.post(
      Uri.parse('$kBaseUrl/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode == 200) {
      await _saveToken(data['access_token'] as String);
      if (data['role'] == 'child') {
        _childToken = data['access_token'] as String;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('child_token', _childToken!);
      }
    }
    return data;
  }

  static Future<List<dynamic>> getAlerts() async {
    await _loadToken();
    final res = await http.get(Uri.parse('$kBaseUrl/alerts'), headers: _authHeaders);
    if (res.statusCode == 200) return jsonDecode(res.body) as List;
    throw Exception('Failed to load alerts (${res.statusCode})');
  }

  static Future<void> markAlertRead(String alertId) async {
    await _loadToken();
    await http.put(Uri.parse('$kBaseUrl/alerts/$alertId/read'), headers: _authHeaders);
  }

  /// Deletes an alert and the stored message. Returns true on success.
  static Future<bool> deleteAlert(String alertId) async {
    await _loadToken();
    final res = await http.delete(Uri.parse('$kBaseUrl/alerts/$alertId'), headers: _authHeaders);
    return res.statusCode == 200;
  }

  static Future<Map<String, dynamic>> createFamily() async {
    await _loadToken();
    final res = await http.post(Uri.parse('$kBaseUrl/family/create'), headers: _authHeaders);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> getFamily() async {
    await _loadToken();
    final res = await http.get(Uri.parse('$kBaseUrl/family/members'), headers: _authHeaders);
    if (res.statusCode == 200) return jsonDecode(res.body) as Map<String, dynamic>;
    throw Exception('Failed to load family (${res.statusCode})');
  }

  static Future<Map<String, dynamic>> joinFamily(String inviteCode) async {
    await _loadToken();
    final res = await http.post(
      Uri.parse('$kBaseUrl/family/join'),
      headers: _authHeaders,
      body: jsonEncode({'invite_code': inviteCode}),
    );
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['detail'] ?? 'Join failed');
    return data;
  }

  static Future<void> removeChild(String childId) async {
    await _loadToken();
    await http.delete(Uri.parse('$kBaseUrl/family/members/$childId'), headers: _authHeaders);
  }

  static Future<List<dynamic>> getRegisteredChildren() async {
    await _loadToken();
    final res = await http.get(Uri.parse('$kBaseUrl/family/registered-children'), headers: _authHeaders);
    if (res.statusCode == 200) return jsonDecode(res.body) as List;
    return [];
  }

  static Future<Map<String, dynamic>> addRegisteredChild({
    required String firstName,
    required String lastName,
    required String idNumber,
  }) async {
    await _loadToken();
    final res = await http.post(
      Uri.parse('$kBaseUrl/family/registered-children'),
      headers: _authHeaders,
      body: jsonEncode({'first_name': firstName, 'last_name': lastName, 'id_number': idNumber}),
    );
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 201) throw Exception(data['detail'] ?? 'Failed to add child');
    return data;
  }

  static Future<void> removeRegisteredChild(String rcId) async {
    await _loadToken();
    await http.delete(Uri.parse('$kBaseUrl/family/registered-children/$rcId'), headers: _authHeaders);
  }

  static Future<void> updateFcmToken(String fcmToken) async {
    await _loadToken();
    if (_token == null) return;
    await http.put(
      Uri.parse('$kBaseUrl/auth/fcm-token'),
      headers: _authHeaders,
      body: jsonEncode({'fcm_token': fcmToken}),
    );
  }

  /// Sends one message notification to the server, which classifies it and,
  /// if it is harmful, stores an alert and notifies the guardian.
  static Future<Map<String, dynamic>> monitor({
    required String text,
    String? sourceApp,
    String? sender,
  }) async {
    // _childToken is set at child login and never cleared - survives guardian logins.
    final prefs = await SharedPreferences.getInstance();
    // Child token only: never send messages under the guardian's account.
    final token = _childToken ?? prefs.getString('child_token');
    if (token == null) return {};
    final res = await http.post(
      Uri.parse('$kBaseUrl/alerts/monitor'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'text': text, 'source_app': sourceApp, 'sender': sender}),
    );
    if (res.statusCode != 200) return {};
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>?> getChildStatus() async {
    await _loadToken();
    final res = await http.get(
      Uri.parse('$kBaseUrl/family/child-status'),
      headers: _authHeaders,
    );
    if (res.statusCode == 200) return jsonDecode(res.body) as Map<String, dynamic>;
    return null;
  }
}
