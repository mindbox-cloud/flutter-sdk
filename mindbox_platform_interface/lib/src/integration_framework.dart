/// Version of the Mindbox Flutter wrapper.
const mindboxFlutterVersion = '2.16.0';

const _flutterVersion = String.fromEnvironment('FLUTTER_VERSION');
const _unknownVersion = 'unknown';
const _versionOfCheckoutWithoutTags = '0.0.0-unknown';
final _versionFormat = RegExp(r'^[A-Za-z0-9._+-]{1,36}$');

/// Flutter and wrapper versions the native SDK reports to Mindbox.
String integrationFramework() => integrationFrameworkOf(_flutterVersion);

/// The value of [integrationFramework] for [flutterVersion].
String integrationFrameworkOf(String flutterVersion) {
  final version = flutterVersion != _versionOfCheckoutWithoutTags &&
          _versionFormat.hasMatch(flutterVersion)
      ? flutterVersion
      : _unknownVersion;
  return 'flutter/$version; mindbox-flutter/$mindboxFlutterVersion';
}
