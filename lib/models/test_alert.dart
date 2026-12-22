/// Answer of POST /alerts/test (the child's "Test protection" button).
class TestAlertResult {
  const TestAlertResult({
    required this.sent,
    required this.notifiedGuardians,
    required this.modelOk,
    required this.modelFlagged,
    this.viaDeviceToken = false,
    this.deviceTokenRejected = false,
  });

  final bool sent;
  final int notifiedGuardians;

  /// The server's model answered (it ran on a fixed sample, not on anything
  /// from this phone).
  final bool modelOk;

  /// The model flagged that sample, as it should.
  final bool modelFlagged;

  /// Sent with the phone's device token, i.e. the same credentials the
  /// background sender uses.
  final bool viaDeviceToken;

  /// The phone's device token was refused (revoked by the guardian?) and the
  /// test fell back to the child's sign-in.
  final bool deviceTokenRejected;

  factory TestAlertResult.fromJson(Map<String, dynamic> j,
          {bool viaDeviceToken = false, bool deviceTokenRejected = false}) =>
      TestAlertResult(
        sent: j['status'] == 'sent',
        notifiedGuardians: (j['notified_guardians'] as num?)?.toInt() ?? 0,
        modelOk: j['model_ok'] != false,
        modelFlagged: j['model_flagged'] == true,
        viaDeviceToken: viaDeviceToken,
        deviceTokenRejected: deviceTokenRejected,
      );
}
