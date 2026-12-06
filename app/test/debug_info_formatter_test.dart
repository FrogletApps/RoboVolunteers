import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robovolunteers/core/utils/app_environment.dart';
import 'package:robovolunteers/core/utils/debug_info_formatter.dart';
import 'package:robovolunteers/features/settings/state/server_info_provider.dart';

void main() {
  group('debug_info_formatter', () {
    test('formats platform names accurately for native and web apps', () {
      expect(
        formatPlatformName(isWeb: false, targetPlatform: TargetPlatform.android),
        equals('Android'),
      );
      expect(
        formatPlatformName(isWeb: false, targetPlatform: TargetPlatform.iOS),
        equals('iOS'),
      );
      expect(
        formatPlatformName(isWeb: true, targetPlatform: TargetPlatform.windows),
        equals('Web App (Windows)'),
      );
      expect(
        formatPlatformName(isWeb: true, targetPlatform: TargetPlatform.iOS),
        equals('Web App (iOS)'),
      );
      expect(
        formatPlatformName(isWeb: true, targetPlatform: TargetPlatform.android),
        equals('Web App (Android)'),
      );
    });

    test('resolves app environment from compile flags, web hosts, and build modes', () {
      expect(
        resolveAppEnvironment(
          compileEnv: 'test',
          isWeb: true,
          isDebug: false,
          isProfile: false,
        ),
        equals(AppEnvironment.test),
      );
      expect(
        resolveAppEnvironment(
          compileEnv: 'live',
          isWeb: true,
          isDebug: true,
          isProfile: false,
        ),
        equals(AppEnvironment.production),
      );
      expect(
        resolveAppEnvironment(
          compileEnv: '',
          host: 'test.robovolunteers.link',
          isWeb: true,
          isDebug: false,
          isProfile: false,
        ),
        equals(AppEnvironment.test),
      );
      expect(
        resolveAppEnvironment(
          compileEnv: '',
          host: 'robovolunteers.link',
          isWeb: true,
          isDebug: false,
          isProfile: false,
        ),
        equals(AppEnvironment.production),
      );
      expect(
        resolveAppEnvironment(
          compileEnv: '',
          host: 'localhost',
          isWeb: true,
          isDebug: true,
          isProfile: false,
        ),
        equals(AppEnvironment.local),
      );
    });

    test('resolves server environment labels for live, test, local, custom, and explicit values', () {
      expect(
        resolveServerEnvironmentLabel(serverUrl: 'https://robovolunteers.link'),
        equals('Live'),
      );
      expect(
        resolveServerEnvironmentLabel(
          serverUrl: 'https://test.robovolunteers.link',
        ),
        equals('Test'),
      );
      expect(
        resolveServerEnvironmentLabel(
          serverUrl: 'https://roboapps-server-test.example.workers.dev',
        ),
        equals('Test'),
      );
      expect(
        resolveServerEnvironmentLabel(serverUrl: 'http://localhost:8080'),
        equals('Local'),
      );
      expect(
        resolveServerEnvironmentLabel(serverUrl: 'http://192.168.1.50:8080'),
        equals('Local'),
      );
      expect(
        resolveServerEnvironmentLabel(
          serverUrl: 'https://custom.example.com',
          serverName: 'Custom Staging (Test)',
        ),
        equals('Test'),
      );
      expect(
        resolveServerEnvironmentLabel(
          serverUrl: 'https://custom.example.com',
          serverName: 'Custom Venue Server',
        ),
        equals('Custom'),
      );
      expect(
        resolveServerEnvironmentLabel(
          serverUrl: 'https://custom.example.com',
          explicitServerEnvironment: 'live',
        ),
        equals('Live'),
      );
      expect(
        resolveServerEnvironmentLabel(serverUrl: ''),
        equals('Unknown'),
      );
    });

    test('resolveCurrentWebUrl strips query parameters and fragments and returns null on native', () {
      expect(
        resolveCurrentWebUrl(
          isWeb: true,
          currentUri: Uri.parse(
            'https://test.robovolunteers.link/settings?invite=RV-SECRET#top',
          ),
        ),
        equals('https://test.robovolunteers.link'),
      );
      expect(
        resolveCurrentWebUrl(
          isWeb: true,
          currentUri: Uri.parse('https://robovolunteers.link/event/RE-V5RC-26-9102'),
        ),
        equals('https://robovolunteers.link'),
      );
      expect(
        resolveCurrentWebUrl(
          isWeb: false,
          currentUri: Uri.parse('https://robovolunteers.link'),
        ),
        isNull,
      );
    });

    test('buildDebugInfoText produces complete sanitized output for Web App on Test server', () {
      final text = buildDebugInfoText(
        appVersion: '2026.12.6+99',
        appEnvironment: AppEnvironment.test,
        serverUrl: 'https://test.robovolunteers.link/',
        serverStatus: ServerInfoStatus.connected,
        serverName: 'RoboApps Server (Test)\u202E\n',
        serverVersion: '\u001B[31mv2026.12.3+1\u001B[0m\r\n',
        isWeb: true,
        targetPlatform: TargetPlatform.windows,
        currentUri: Uri.parse(
          'https://test.robovolunteers.link/settings?invite=SECRET',
        ),
      );

      expect(
        text,
        equals(
          'RoboVolunteers: v2026.12.6+99\n'
          'App Environment: Test\n'
          'Platform: Web App (Windows)\n'
          'Current URL: https://test.robovolunteers.link\n'
          'Server: RoboApps Server (Test)\n'
          'Server Version: v2026.12.3+1\n'
          'Server URL: https://test.robovolunteers.link\n'
          'Server Environment: Test',
        ),
      );
    });

    test('buildDebugInfoText produces complete output for native Android on Live server and handles unavailable state', () {
      final nativeLive = buildDebugInfoText(
        appVersion: 'v2026.12.6+99',
        appEnvironment: AppEnvironment.production,
        serverUrl: 'https://robovolunteers.link',
        serverStatus: ServerInfoStatus.connected,
        serverName: 'RoboApps Server',
        serverVersion: 'v2026.12.3+1',
        isWeb: false,
        targetPlatform: TargetPlatform.android,
      );

      expect(
        nativeLive,
        equals(
          'RoboVolunteers: v2026.12.6+99\n'
          'App Environment: Live\n'
          'Platform: Android\n'
          'Server: RoboApps Server\n'
          'Server Version: v2026.12.3+1\n'
          'Server URL: https://robovolunteers.link\n'
          'Server Environment: Live',
        ),
      );

      final unavailable = buildDebugInfoText(
        appVersion: '2026.12.6+99',
        appEnvironment: AppEnvironment.production,
        serverUrl: 'https://robovolunteers.link',
        serverStatus: ServerInfoStatus.unavailable,
        isWeb: false,
        targetPlatform: TargetPlatform.iOS,
      );

      expect(unavailable, contains('Platform: iOS'));
      expect(unavailable, contains('Server: Unknown'));
      expect(unavailable, contains('Server Version: Unavailable'));
      expect(unavailable, contains('Server URL: https://robovolunteers.link'));
      expect(unavailable, contains('Server Environment: Live'));
    });
  });
}
