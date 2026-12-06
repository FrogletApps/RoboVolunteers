import 'package:flutter/foundation.dart';

/// Deployment environment for the RoboVolunteers client.
enum AppEnvironment {
  local,
  test,
  production,
}

final RegExp _privateIpPattern = RegExp(
  r'^(192\.168\.|10\.|172\.(1[6-9]|2[0-9]|3[01])\.)',
);

/// Resolves [AppEnvironment] from explicit compile flags, web hostname,
/// configured base URL, and Flutter build mode.
AppEnvironment resolveAppEnvironment({
  required String compileEnv,
  String? appBaseUrl,
  String? host,
  required bool isWeb,
  required bool isDebug,
  required bool isProfile,
}) {
  final normalizedCompileEnv = compileEnv.trim().toLowerCase();
  if (normalizedCompileEnv == 'local' ||
      normalizedCompileEnv == 'dev' ||
      normalizedCompileEnv == 'development') {
    return AppEnvironment.local;
  }
  if (normalizedCompileEnv == 'test' || normalizedCompileEnv == 'staging') {
    return AppEnvironment.test;
  }
  if (normalizedCompileEnv == 'live' ||
      normalizedCompileEnv == 'prod' ||
      normalizedCompileEnv == 'production') {
    return AppEnvironment.production;
  }

  if (isWeb && host != null && host.trim().isNotEmpty) {
    final normalizedHost = host.trim().toLowerCase();
    if (normalizedHost == 'localhost' ||
        normalizedHost == '127.0.0.1' ||
        normalizedHost == '0.0.0.0' ||
        normalizedHost.endsWith('.local') ||
        _privateIpPattern.hasMatch(normalizedHost)) {
      return AppEnvironment.local;
    }
    if (normalizedHost.startsWith('test.') ||
        normalizedHost.contains('-test.') ||
        normalizedHost.startsWith('robovolunteers-test.')) {
      return AppEnvironment.test;
    }
    if (normalizedHost == 'robovolunteers.link' ||
        normalizedHost == 'www.robovolunteers.link' ||
        (normalizedHost.startsWith('roboref-volunteer-hub.') &&
            normalizedHost.endsWith('.workers.dev'))) {
      return AppEnvironment.production;
    }
  }

  if (appBaseUrl != null && appBaseUrl.trim().isNotEmpty) {
    final baseHost = (Uri.tryParse(appBaseUrl.trim())?.host ?? '')
        .trim()
        .toLowerCase();
    if (baseHost == 'localhost' ||
        baseHost == '127.0.0.1' ||
        baseHost == '0.0.0.0' ||
        baseHost.endsWith('.local') ||
        _privateIpPattern.hasMatch(baseHost)) {
      return AppEnvironment.local;
    }
    if (baseHost.startsWith('test.') || baseHost.contains('-test.')) {
      return AppEnvironment.test;
    }
  }

  if (!isWeb && (isDebug || isProfile)) {
    return AppEnvironment.local;
  }

  return AppEnvironment.production;
}

/// Retrieves the active [AppEnvironment] for the running app.
AppEnvironment getAppEnvironment() {
  const compileEnv = String.fromEnvironment('APP_ENV');
  const appBaseUrl = String.fromEnvironment('APP_BASE_URL');
  String? host;
  if (kIsWeb) {
    try {
      host = Uri.base.host;
    } catch (_) {
      host = null;
    }
  }
  return resolveAppEnvironment(
    compileEnv: compileEnv,
    appBaseUrl: appBaseUrl,
    host: host,
    isWeb: kIsWeb,
    isDebug: kDebugMode,
    isProfile: kProfileMode,
  );
}
