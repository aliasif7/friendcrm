import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../config/api_config.dart';

/// Result of comparing this install's build number to the API minimum.
class ForceUpdateRequirement {
  const ForceUpdateRequirement({
    required this.required,
    required this.currentBuild,
    required this.minBuild,
    this.updateUrl,
  });

  final bool required;
  final int currentBuild;
  final int minBuild;
  final String? updateUrl;

  static const none = ForceUpdateRequirement(
    required: false,
    currentBuild: 0,
    minBuild: 0,
  );
}

/// True when [currentBuild] is below a positive [minBuild].
///
/// A min of 0 means the server is not enforcing updates.
bool isBuildBelowMinimum({required int currentBuild, required int minBuild}) {
  if (minBuild <= 0) return false;
  return currentBuild < minBuild;
}

/// Fetches `/v1/app/version` and decides whether this install must update.
///
/// Fail-open: network / parse errors return [ForceUpdateRequirement.none] so
/// a flaky API cannot brick Ember. Once the server reports a higher minimum,
/// the UI blocks until the user updates via TestFlight / Play.
class ForceUpdateChecker {
  ForceUpdateChecker({
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 8),
    Future<PackageInfo> Function()? loadPackageInfo,
  })  : _http = httpClient ?? http.Client(),
        _loadPackageInfo = loadPackageInfo ?? PackageInfo.fromPlatform;

  final http.Client _http;
  final Duration timeout;
  final Future<PackageInfo> Function() _loadPackageInfo;

  Future<ForceUpdateRequirement> check() async {
    try {
      final info = await _loadPackageInfo();
      final currentBuild = int.tryParse(info.buildNumber) ?? 0;
      final uri = Uri.parse('${ApiConfig.v1}/app/version');
      final res = await _http
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(timeout);
      if (res.statusCode != 200 || res.body.isEmpty) {
        return ForceUpdateRequirement(
          required: false,
          currentBuild: currentBuild,
          minBuild: 0,
        );
      }
      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) {
        return ForceUpdateRequirement(
          required: false,
          currentBuild: currentBuild,
          minBuild: 0,
        );
      }
      final platformKey = _platformKey();
      final platform = decoded[platformKey];
      if (platform is! Map<String, dynamic>) {
        return ForceUpdateRequirement(
          required: false,
          currentBuild: currentBuild,
          minBuild: 0,
        );
      }
      final minBuild = _asInt(platform['minBuildNumber']);
      final updateUrl = platform['updateUrl'] as String?;
      final required = isBuildBelowMinimum(
        currentBuild: currentBuild,
        minBuild: minBuild,
      );
      return ForceUpdateRequirement(
        required: required,
        currentBuild: currentBuild,
        minBuild: minBuild,
        updateUrl: (updateUrl != null && updateUrl.isNotEmpty) ? updateUrl : null,
      );
    } on TimeoutException {
      debugPrint('ForceUpdateChecker: timed out; allowing app');
      return ForceUpdateRequirement.none;
    } catch (e) {
      debugPrint('ForceUpdateChecker: $e');
      return ForceUpdateRequirement.none;
    }
  }

  static String _platformKey() {
    if (kIsWeb) return 'ios';
    if (Platform.isAndroid) return 'android';
    return 'ios';
  }

  static int _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }
}
