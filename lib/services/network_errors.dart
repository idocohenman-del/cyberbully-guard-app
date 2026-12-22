/// Turns low-level network failures into messages that say what is actually
/// wrong. "No internet" was shown for every failure before, also when the
/// phone was online and only the (free, sleeping) server was slow to answer.
/// Pure Dart: unit-tested in test/round3_logic_test.dart.
library;

enum NetworkProblem {
  /// The phone has no network or can't resolve names (airplane mode, no
  /// Wi-Fi, emulator without network).
  offline,

  /// Online, but the server refused or dropped the connection (restarting).
  serverUnreachable,

  /// The connection was cut mid-way (weak signal, server restart).
  interrupted,

  /// TLS / certificate trouble (clock wrong, captive portal, proxy).
  secure,
}

NetworkProblem classifyNetworkError(String error) {
  final e = error.toLowerCase();
  if (e.contains('failed host lookup') ||
      e.contains('no address associated') ||
      e.contains('network is unreachable') ||
      e.contains('nodename nor servname')) {
    return NetworkProblem.offline;
  }
  if (e.contains('handshake') || e.contains('certificate') || e.contains('tls')) {
    return NetworkProblem.secure;
  }
  if (e.contains('connection refused') || e.contains('connection timed out')) {
    return NetworkProblem.serverUnreachable;
  }
  if (e.contains('connection reset') ||
      e.contains('connection closed') ||
      e.contains('broken pipe') ||
      e.contains('software caused connection abort')) {
    return NetworkProblem.interrupted;
  }
  return NetworkProblem.offline;
}

String networkMessage(NetworkProblem p) => switch (p) {
      NetworkProblem.offline =>
        'No internet connection. Check Wi-Fi or mobile data and try again.',
      NetworkProblem.serverUnreachable =>
        'Can\'t reach the CyberBully Guard server right now. It may be starting up; '
            'try again in a minute.',
      NetworkProblem.interrupted =>
        'The connection dropped. Try again (the server may have been waking up).',
      NetworkProblem.secure =>
        'A secure connection couldn\'t be made. Check the phone\'s date and time, '
            'or sign in to the Wi-Fi network if it has a login page.',
    };
