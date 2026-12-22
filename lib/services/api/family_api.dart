part of '../api_service.dart';

/// The family: members, registered children, settings, co-guardians, phones.
abstract final class _FamilyApi {
  static Future<Map<String, dynamic>> createFamily() async =>
      _asMap(await _send('POST', '/family/create'));

  static Future<Map<String, dynamic>> getFamily() async {
    try {
      return _asMap(await _send('GET', '/family/members'));
    } on ApiException catch (e) {
      if (e.statusCode == 404) return {};
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> joinFamily(String inviteCode) async =>
      _asMap(await _send('POST', '/family/join', body: {'invite_code': inviteCode}));

  static Future<void> removeChild(String childId) =>
      _send('DELETE', '/family/members/$childId');

  static Future<List<dynamic>> getRegisteredChildren() async =>
      (_asList(await _send('GET', '/family/registered-children'))) ?? const [];

  static Future<Map<String, dynamic>> addRegisteredChild({
    required String firstName,
    required String lastName,
    required String idNumber,
  }) async =>
      _asMap(await _send('POST', '/family/registered-children', body: {
        'first_name': firstName,
        'last_name': lastName,
        'id_number': idNumber,
      }));

  static Future<void> removeRegisteredChild(String rcId) =>
      _send('DELETE', '/family/registered-children/$rcId');

  static Future<FamilySettings> getSettings() async =>
      FamilySettings.fromJson(_asMap(await _send('GET', '/family/settings')));

  static Future<FamilySettings> updateSettings(Map<String, dynamic> changes) async =>
      FamilySettings.fromJson(
          _asMap(await _send('PUT', '/family/settings', body: changes)));

  static Future<String> rotateInviteCode() async =>
      _stringOrThrow(_asMap(await _send('POST', '/family/invite/rotate'))['invite_code']);

  static Future<GuardiansInfo> getGuardians() async =>
      GuardiansInfo.fromJson(_asMap(await _send('GET', '/family/guardians')));

  static Future<Map<String, dynamic>> inviteGuardian() async =>
      _asMap(await _send('POST', '/family/guardians/invite'));

  static Future<Map<String, dynamic>> joinAsGuardian(String code) async =>
      _asMap(await _send('POST', '/family/guardians/join', body: {'code': code.trim().toUpperCase()}));

  static Future<void> removeGuardian(String guardianId) =>
      _send('DELETE', '/family/guardians/$guardianId');

  static Future<List<ChildDevice>> getDevices() async =>
      ((_asList(await _send('GET', '/family/devices'))) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ChildDevice.fromJson)
          .toList();

  static Future<void> revokeDevice(String deviceId) => _send('DELETE', '/family/devices/$deviceId');
}
