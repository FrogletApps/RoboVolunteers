import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robovolunteers/core/utils/app_environment.dart';
import 'package:robovolunteers/features/settings/state/server_info_provider.dart';
import 'package:robovolunteers/main.dart';

void main() {
  group('resolveAppEnvironment', () {
    test('resolves based on compile-time APP_ENV flag', () {
      expect(
        resolveAppEnvironment(
          compileEnv: 'local',
          isWeb: false,
          isDebug: false,
          isProfile: false,
        ),
        AppEnvironment.local,
      );
      expect(
        resolveAppEnvironment(
          compileEnv: 'dev',
          isWeb: false,
          isDebug: false,
          isProfile: false,
        ),
        AppEnvironment.local,
      );
      expect(
        resolveAppEnvironment(
          compileEnv: 'development',
          isWeb: false,
          isDebug: false,
          isProfile: false,
        ),
        AppEnvironment.local,
      );
      expect(
        resolveAppEnvironment(
          compileEnv: 'test',
          isWeb: false,
          isDebug: false,
          isProfile: false,
        ),
        AppEnvironment.test,
      );
      expect(
        resolveAppEnvironment(
          compileEnv: 'staging',
          isWeb: false,
          isDebug: false,
          isProfile: false,
        ),
        AppEnvironment.test,
      );
      expect(
        resolveAppEnvironment(
          compileEnv: 'live',
          isWeb: false,
          isDebug: true,
          isProfile: false,
        ),
        AppEnvironment.production,
      );
      expect(
        resolveAppEnvironment(
          compileEnv: 'prod',
          isWeb: false,
          isDebug: true,
          isProfile: false,
        ),
        AppEnvironment.production,
      );
      expect(
        resolveAppEnvironment(
          compileEnv: 'production',
          isWeb: false,
          isDebug: true,
          isProfile: false,
        ),
        AppEnvironment.production,
      );
    });

    test('resolves local web hosts to AppEnvironment.local', () {
      const localHosts = [
        'localhost',
        '127.0.0.1',
        '0.0.0.0',
        'robovolunteers.local',
        '192.168.1.100',
        '10.0.0.5',
        '172.16.0.1',
      ];

      for (final host in localHosts) {
        expect(
          resolveAppEnvironment(
            compileEnv: '',
            host: host,
            isWeb: true,
            isDebug: false,
            isProfile: false,
          ),
          AppEnvironment.local,
          reason: 'Host "$host" should resolve to local environment',
        );
      }
    });

    test('resolves test and preview web hosts to AppEnvironment.test', () {
      const testHosts = [
        'test.robovolunteers.link',
        'robovolunteers-test.frogletapps.workers.dev',
        'abc123-robovolunteers-test.frogletapps.workers.dev',
        'feature-test.workers.dev',
        'abc123-roboref-volunteer-hub.frogletapps.workers.dev',
      ];

      for (final host in testHosts) {
        expect(
          resolveAppEnvironment(
            compileEnv: '',
            host: host,
            isWeb: true,
            isDebug: false,
            isProfile: false,
          ),
          AppEnvironment.test,
          reason: 'Host "$host" should resolve to test environment',
        );
      }
    });

    test('resolves live/production web hosts to AppEnvironment.production', () {
      const prodHosts = [
        'robovolunteers.link',
        'www.robovolunteers.link',
        'roboref-volunteer-hub.frogletapps.workers.dev',
      ];

      for (final host in prodHosts) {
        expect(
          resolveAppEnvironment(
            compileEnv: '',
            host: host,
            isWeb: true,
            isDebug: false,
            isProfile: false,
          ),
          AppEnvironment.production,
          reason: 'Host "$host" should resolve to production environment',
        );
      }
    });

    test('resolves native platform modes', () {
      expect(
        resolveAppEnvironment(
          compileEnv: '',
          isWeb: false,
          isDebug: true,
          isProfile: false,
        ),
        AppEnvironment.local,
      );
      expect(
        resolveAppEnvironment(
          compileEnv: '',
          isWeb: false,
          isDebug: false,
          isProfile: true,
        ),
        AppEnvironment.test,
      );
      expect(
        resolveAppEnvironment(
          compileEnv: '',
          isWeb: false,
          isDebug: false,
          isProfile: false,
        ),
        AppEnvironment.production,
      );
    });
  });

  group('getAppTitle', () {
    test('returns correct title for each environment', () {
      expect(getAppTitle(AppEnvironment.local), 'RoboVolunteers Local');
      expect(getAppTitle(AppEnvironment.test), 'RoboVolunteers Test');
      expect(getAppTitle(AppEnvironment.production), 'RoboVolunteers');
    });
  });

  group('RoboVolunteersApp MaterialApp.title', () {
    for (final entry in {
      AppEnvironment.local: 'RoboVolunteers Local',
      AppEnvironment.test: 'RoboVolunteers Test',
      AppEnvironment.production: 'RoboVolunteers',
    }.entries) {
      testWidgets('sets MaterialApp title to "${entry.value}" for ${entry.key}',
          (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appEnvironmentProvider.overrideWithValue(entry.key),
            ],
            child: const RoboVolunteersApp(firebaseReady: false),
          ),
        );

        final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(materialApp.title, entry.value);
      });
    }
  });

  group('PWA Manifests & Web Shell', () {
    test('validates manifest.json (Live)', () {
      final file = File('web/manifest.json');
      expect(file.existsSync(), isTrue);
      final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      expect(json['name'], 'RoboVolunteers');
      expect(json['short_name'], 'RoboVolunteers');
    });

    test('validates manifest-test.json (Test)', () {
      final file = File('web/manifest-test.json');
      expect(file.existsSync(), isTrue);
      final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      expect(json['name'], 'RoboVolunteers Test');
      expect(json['short_name'], 'RoboVolunteers Test');
    });

    test('validates manifest-local.json (Local)', () {
      final file = File('web/manifest-local.json');
      expect(file.existsSync(), isTrue);
      final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      expect(json['name'], 'RoboVolunteers Local');
      expect(json['short_name'], 'RoboVolunteers Local');
    });

    test('web/index.html updates title, meta tags, and manifest by hostname',
        () {
      final file = File('web/index.html');
      expect(file.existsSync(), isTrue);
      final html = file.readAsStringSync();
      expect(html, contains('<title>RoboVolunteers</title>'));
      expect(
        html,
        contains('<meta name="application-name" content="RoboVolunteers">'),
      );
      expect(html, contains('RoboVolunteers Local'));
      expect(html, contains('RoboVolunteers Test'));
      expect(html, contains('manifest-local.json'));
      expect(html, contains('manifest-test.json'));
      expect(html, contains('document.title = title;'));
    });
  });
}
