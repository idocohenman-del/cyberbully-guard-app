/// The app's version, as in pubspec.yaml (`version:`). There is no
/// package_info plugin in this project, so it is a constant;
/// test/round11_logic_test.dart fails if it drifts from pubspec.yaml.
const String kAppVersion = '1.0.0+1';

/// "1.0.0 (build 1)".
String appVersionLabel([String v = kAppVersion]) {
  final parts = v.split('+');
  return parts.length == 2 ? '${parts[0]} (build ${parts[1]})' : v;
}
