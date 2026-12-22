import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindbox_platform_interface/src/integration_framework.dart';

void main() {
  test('reports Flutter and the wrapper', () {
    expect(
      integrationFrameworkOf('3.47.8'),
      'flutter/3.47.8; mindbox-flutter/$mindboxFlutterVersion',
    );
  });

  test('keeps a prerelease Flutter version', () {
    expect(
      integrationFrameworkOf('3.48.0-1.2.pre'),
      'flutter/3.48.0-1.2.pre; mindbox-flutter/$mindboxFlutterVersion',
    );
  });

  test('reports unknown when the build does not expose the Flutter version',
      () {
    expect(
      integrationFrameworkOf(''),
      'flutter/unknown; mindbox-flutter/$mindboxFlutterVersion',
    );
  });

  test('reports unknown for a version with characters outside the format', () {
    for (final version in ['3.47.8 beta', '3.47.8\n', 'три', '3,47']) {
      expect(
        integrationFrameworkOf(version),
        'flutter/unknown; mindbox-flutter/$mindboxFlutterVersion',
        reason: 'version <$version>',
      );
    }
  });

  test('reports unknown for a version longer than 36 characters', () {
    expect(
      integrationFrameworkOf('3.48.0-${'a' * 30}'),
      'flutter/unknown; mindbox-flutter/$mindboxFlutterVersion',
    );
  });

  test('reports unknown for Flutter built from a checkout without tags', () {
    expect(
      integrationFrameworkOf('0.0.0-unknown'),
      'flutter/unknown; mindbox-flutter/$mindboxFlutterVersion',
    );
  });

  test('takes the Flutter version from the build', () {
    const flutterVersion = String.fromEnvironment('FLUTTER_VERSION');

    expect(integrationFramework(), integrationFrameworkOf(flutterVersion));
  });

  test(
      'stays inside the format the native SDKs accept with the longest version',
      () {
    final longestVersion = '3.48.0-${'a' * 29}';

    final value = integrationFrameworkOf(longestVersion);

    expect(
      value,
      'flutter/$longestVersion; mindbox-flutter/$mindboxFlutterVersion',
    );
    expect(longestVersion.length, 36);
    expect(value, matches(RegExp(r'^[A-Za-z0-9 ._+\-/;]+$')));
    expect(value.length, lessThanOrEqualTo(128));
  });

  test('carries the version of every package of the wrapper', () {
    for (final package in [
      'mindbox',
      'mindbox_android',
      'mindbox_ios',
      'mindbox_platform_interface',
    ]) {
      final pubspec = File('../$package/pubspec.yaml').readAsStringSync();
      final version =
          RegExp(r'^version:\s*(\S+)', multiLine: true).firstMatch(pubspec)![1];

      expect(mindboxFlutterVersion, version, reason: 'package <$package>');
    }
  });
}
