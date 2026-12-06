import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/utils/app_environment.dart';
import '../../../core/utils/server_info_sanitizer.dart';

/// Connection status for querying RoboAppsServer metadata.
enum ServerInfoStatus {
  checking,
  connected,
  unavailable,
}

/// Normalizes a raw server base URL, stripping trailing slashes and `/api/version`
/// or `/api/health` suffixes if present.
String normalizeServerBaseUrl(String rawUrl) {
  var url = rawUrl.trim();
  if (url.isEmpty) return '';
  if (!url.startsWith('http://') && !url.startsWith('https://')) {
    url = 'https://$url';
  }
  url = url.replaceAll(RegExp(r'/+$'), '');
  if (url.endsWith('/api/health')) {
    url = url.substring(0, url.length - '/api/health'.length);
  } else if (url.endsWith('/api/version')) {
    url = url.substring(0, url.length - '/api/version'.length);
  }
  return url;
}

/// Builds the `/api/version` URI for the given server base URL.
Uri? buildVersionUri(String rawUrl) {
  final base = normalizeServerBaseUrl(rawUrl);
  if (base.isEmpty) return null;
  return Uri.tryParse('$base/api/version');
}

/// Builds the `/api/health` URI for the given server base URL.
Uri? buildHealthCheckUri(String rawUrl) {
  final base = normalizeServerBaseUrl(rawUrl);
  if (base.isEmpty) return null;
  return Uri.tryParse('$base/api/health');
}

/// Resolves the RoboAppsServer base URL for the active environment.
String resolveRoboServerBaseUrl({
  AppEnvironment? environment,
  String? compileServerUrl,
  String? webOrigin,
  bool isWeb = kIsWeb,
}) {
  final configured = normalizeServerBaseUrl(
    compileServerUrl ?? const String.fromEnvironment('ROBO_SERVER_BASE_URL'),
  );
  if (configured.isNotEmpty) {
    return configured;
  }

  if (isWeb) {
    try {
      final origin = webOrigin ??
          (Uri.base.origin.startsWith('http') ? Uri.base.origin : null);
      if (origin != null) {
        final host = Uri.tryParse(origin)?.host.toLowerCase() ?? '';
        if (host == 'robovolunteers.link' ||
            host == 'test.robovolunteers.link') {
          return normalizeServerBaseUrl(origin);
        }
      }
    } catch (_) {}
  }

  final env = environment ?? getAppEnvironment();
  switch (env) {
    case AppEnvironment.test:
      return 'https://test.robovolunteers.link';
    case AppEnvironment.local:
    case AppEnvironment.production:
      return 'https://robovolunteers.link';
  }
}

/// State holding RoboAppsServer identity and version metadata for Settings.
@immutable
class ServerInfoState {
  static const Object _unset = Object();

  final String serverUrl;
  final ServerInfoStatus status;
  final String? serverName;
  final String? serverVersion;
  final String? serverEnvironment;

  const ServerInfoState({
    required this.serverUrl,
    this.status = ServerInfoStatus.checking,
    this.serverName,
    this.serverVersion,
    this.serverEnvironment,
  });

  ServerInfoState copyWith({
    String? serverUrl,
    ServerInfoStatus? status,
    Object? serverName = _unset,
    Object? serverVersion = _unset,
    Object? serverEnvironment = _unset,
  }) {
    return ServerInfoState(
      serverUrl: serverUrl ?? this.serverUrl,
      status: status ?? this.status,
      serverName: identical(serverName, _unset)
          ? this.serverName
          : serverName as String?,
      serverVersion: identical(serverVersion, _unset)
          ? this.serverVersion
          : serverVersion as String?,
      serverEnvironment: identical(serverEnvironment, _unset)
          ? this.serverEnvironment
          : serverEnvironment as String?,
    );
  }
}

final serverInfoHttpClientProvider = Provider<http.Client?>((ref) => null);
final appEnvironmentProvider = Provider<AppEnvironment?>((ref) => null);

final serverInfoProvider =
    NotifierProvider<ServerInfoNotifier, ServerInfoState>(
  ServerInfoNotifier.new,
);

/// Fetches and exposes RoboAppsServer `/api/version` (with `/api/health` fallback) metadata.
class ServerInfoNotifier extends Notifier<ServerInfoState> {
  bool _isFetching = false;

  @override
  ServerInfoState build() {
    final env = ref.watch(appEnvironmentProvider) ?? getAppEnvironment();
    final serverUrl = resolveRoboServerBaseUrl(environment: env);
    return ServerInfoState(
      serverUrl: serverUrl,
      status: ServerInfoStatus.checking,
    );
  }

  /// Queries `/api/version` and falls back to `/api/health` if needed.
  Future<void> fetchServerInfo() async {
    if (_isFetching) return;
    _isFetching = true;

    final injectedClient = ref.read(serverInfoHttpClientProvider);
    final client = injectedClient ?? http.Client();
    final ownsClient = injectedClient == null;

    try {
      final targetUrl = state.serverUrl;
      final versionUri = buildVersionUri(targetUrl);
      if (versionUri == null) {
        if (ref.mounted) {
          state = state.copyWith(
            status: ServerInfoStatus.unavailable,
            serverName: null,
            serverVersion: null,
            serverEnvironment: null,
          );
        }
        return;
      }

      var serverInfo = const ServerInfo();
      var reachedServer = false;

      try {
        final versionRes = await client
            .get(versionUri, headers: const {'Accept': 'application/json'})
            .timeout(const Duration(seconds: 5));
        if (!ref.mounted) return;
        if (versionRes.statusCode == 200) {
          reachedServer = true;
          serverInfo = parseServerInfoFromResponse(
            body: versionRes.body,
            headers: versionRes.headers,
          );
        }
      } catch (_) {
        // Fall through to /api/health fallback
      }

      if (!ref.mounted) return;

      if (!reachedServer ||
          serverInfo.serverName == null ||
          serverInfo.serverVersion == null) {
        final healthUri = buildHealthCheckUri(targetUrl);
        if (healthUri != null) {
          try {
            final healthRes = await client
                .get(healthUri, headers: const {'Accept': 'application/json'})
                .timeout(const Duration(seconds: 5));
            if (!ref.mounted) return;
            if (healthRes.statusCode == 200) {
              reachedServer = true;
              final healthInfo = parseServerInfoFromResponse(
                body: healthRes.body,
                headers: healthRes.headers,
              );
              serverInfo = ServerInfo(
                serverName: serverInfo.serverName ?? healthInfo.serverName,
                serverVersion:
                    serverInfo.serverVersion ?? healthInfo.serverVersion,
                serverEnvironment:
                    serverInfo.serverEnvironment ?? healthInfo.serverEnvironment,
              );
            }
          } catch (_) {
            // Keep any partial info from /api/version or fall back to unavailable
          }
        }
      }

      if (!ref.mounted) return;

      if (reachedServer || serverInfo.serverVersion != null) {
        state = state.copyWith(
          status: ServerInfoStatus.connected,
          serverName: serverInfo.serverName,
          serverVersion: serverInfo.serverVersion,
          serverEnvironment: serverInfo.serverEnvironment,
        );
      } else {
        state = state.copyWith(
          status: ServerInfoStatus.unavailable,
          serverName: null,
          serverVersion: null,
          serverEnvironment: null,
        );
      }
    } finally {
      _isFetching = false;
      if (ownsClient) {
        client.close();
      }
    }
  }
}
