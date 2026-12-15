import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:friend_crm/services/force_update.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  test('isBuildBelowMinimum ignores zero min and outdated only when lower', () {
    expect(isBuildBelowMinimum(currentBuild: 10, minBuild: 0), isFalse);
    expect(isBuildBelowMinimum(currentBuild: 14, minBuild: 14), isFalse);
    expect(isBuildBelowMinimum(currentBuild: 15, minBuild: 14), isFalse);
    expect(isBuildBelowMinimum(currentBuild: 13, minBuild: 14), isTrue);
  });

  test('ForceUpdateChecker requires update when server min is higher', () async {
    final client = MockClient((request) async {
      expect(request.url.path, endsWith('/app/version'));
      return http.Response(
        jsonEncode({
          'ios': {'minBuildNumber': 14, 'updateUrl': 'itms-beta://'},
          'android': {'minBuildNumber': 0, 'updateUrl': null},
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final checker = ForceUpdateChecker(
      httpClient: client,
      loadPackageInfo: () async => PackageInfo(
        appName: 'Ember',
        packageName: 'com.friendcrm.friendCrm',
        version: '1.0.0',
        buildNumber: '10',
      ),
    );

    final result = await checker.check();
    expect(result.required, isTrue);
    expect(result.currentBuild, 10);
    expect(result.minBuild, 14);
    expect(result.updateUrl, 'itms-beta://');
  });

  test('ForceUpdateChecker fails open on timeout', () async {
    final client = MockClient((request) async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return http.Response('{}', 200);
    });

    final checker = ForceUpdateChecker(
      httpClient: client,
      timeout: const Duration(milliseconds: 1),
      loadPackageInfo: () async => PackageInfo(
        appName: 'Ember',
        packageName: 'com.friendcrm.friendCrm',
        version: '1.0.0',
        buildNumber: '10',
      ),
    );

    final result = await checker.check();
    expect(result.required, isFalse);
  });

  test('ForceUpdateChecker allows current build at or above min', () async {
    final client = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'ios': {'minBuildNumber': 10, 'updateUrl': 'itms-beta://'},
          'android': {'minBuildNumber': 0, 'updateUrl': null},
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final checker = ForceUpdateChecker(
      httpClient: client,
      loadPackageInfo: () async => PackageInfo(
        appName: 'Ember',
        packageName: 'com.friendcrm.friendCrm',
        version: '1.0.0',
        buildNumber: '10',
      ),
    );

    final result = await checker.check();
    expect(result.required, isFalse);
    expect(result.minBuild, 10);
  });
}
