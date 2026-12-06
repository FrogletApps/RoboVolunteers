import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:robovolunteers/core/theme/theme_controller.dart';
import 'package:robovolunteers/core/utils/app_environment.dart';
import 'package:robovolunteers/core/utils/url_utils.dart';
import 'package:robovolunteers/features/auth_invites/services/auth_service.dart';
import 'package:robovolunteers/features/auth_invites/state/auth_provider.dart';
import 'package:robovolunteers/features/profile/models/volunteer_model.dart';
import 'package:robovolunteers/features/settings/screens/changelog_screen.dart';
import 'package:robovolunteers/features/settings/screens/privacy_policy_screen.dart';
import 'package:robovolunteers/features/settings/screens/settings_screen.dart';
import 'package:robovolunteers/features/settings/state/server_info_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const testSession = AuthSession(
    uid: 'vol-test',
    email: 'volunteer@example.co.uk',
    inviteVerified: true,
    isAdmin: false,
  );
  const testProfile = VolunteerModel(
    id: 'vol-test',
    name: 'Test Volunteer',
    email: 'volunteer@example.co.uk',
    qualifications: ['ref'],
    forwardingAddress: 'vol-test@volunteer.roboref.app',
  );

  Future<void> pumpSettingsScreen(
    WidgetTester tester, {
    Future<bool> Function(String url)? onOpenUrl,
    Future<bool> Function(String email)? onOpenEmail,
    String? overrideVersion,
    http.Client? httpClient,
    AppEnvironment environment = AppEnvironment.production,
    Size surfaceSize = const Size(800, 1600),
  }) async {
    tester.view.physicalSize = surfaceSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final authBackend = InMemoryAuthBackend(
      initialSession: testSession,
      initialProfile: testProfile,
    );
    addTearDown(authBackend.dispose);

    final mockHttpClient = httpClient ??
        MockClient((request) async {
          if (request.url.path == '/api/version') {
            return http.Response(
              '{"server":"RoboApps Server","version":"v2026.12.3+1"}',
              200,
            );
          }
          return http.Response('Not Found', 404);
        });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authBackendProvider.overrideWithValue(authBackend),
          serverInfoHttpClientProvider.overrideWithValue(mockHttpClient),
          appEnvironmentProvider.overrideWithValue(environment),
        ],
        child: MaterialApp(
          home: SettingsScreen(
            onOpenUrl: onOpenUrl,
            onOpenEmail: onOpenEmail,
            overrideVersion: overrideVersion,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('SettingsScreen About Sections & Contact Us', () {
    testWidgets(
      'displays About Volunteering (roles guide & certification courses) above About RoboVolunteers (view source & Contact Us)',
      (tester) async {
        final launchedUrls = <String>[];
        await pumpSettingsScreen(
          tester,
          onOpenUrl: (url) async {
            launchedUrls.add(url);
            return true;
          },
        );

        final aboutVolunteeringFinder = find.text('About Volunteering');
        final rolesGuideTile =
            find.widgetWithText(ListTile, 'Volunteer Roles Guide');
        final certificationTile =
            find.widgetWithText(ListTile, 'VEX Certification Courses');
        final aboutAppFinder = find.text('About RoboVolunteers');
        final currentVersionTitle = find.text('Current Version');
        final changelogTile = find.widgetWithText(ListTile, 'Change Log');
        final viewSourceTile =
            find.widgetWithText(ListTile, 'View Source on GitHub');
        final privacyPolicyTile =
            find.widgetWithText(ListTile, 'Privacy Policy');
        final contactUsTile = find.widgetWithText(ListTile, 'Contact Us');

        expect(aboutVolunteeringFinder, findsOneWidget);
        expect(rolesGuideTile, findsOneWidget);
        expect(certificationTile, findsOneWidget);
        expect(aboutAppFinder, findsOneWidget);
        expect(currentVersionTitle, findsOneWidget);
        expect(changelogTile, findsOneWidget);
        expect(viewSourceTile, findsOneWidget);
        expect(privacyPolicyTile, findsOneWidget);
        expect(contactUsTile, findsOneWidget);

        final aboutVolunteeringY =
            tester.getTopLeft(aboutVolunteeringFinder).dy;
        final rolesGuideY = tester.getTopLeft(rolesGuideTile).dy;
        final certificationY = tester.getTopLeft(certificationTile).dy;
        final aboutAppY = tester.getTopLeft(aboutAppFinder).dy;
        final currentVersionY = tester.getTopLeft(currentVersionTitle).dy;
        final changelogY = tester.getTopLeft(changelogTile).dy;
        final viewSourceY = tester.getTopLeft(viewSourceTile).dy;
        final privacyPolicyY = tester.getTopLeft(privacyPolicyTile).dy;
        final contactUsY = tester.getTopLeft(contactUsTile).dy;

        expect(aboutVolunteeringY, lessThan(rolesGuideY));
        expect(rolesGuideY, lessThan(certificationY));
        expect(certificationY, lessThan(aboutAppY));
        expect(aboutAppY, lessThan(currentVersionY));
        expect(currentVersionY, lessThan(changelogY));
        expect(changelogY, lessThan(viewSourceY));
        expect(viewSourceY, lessThan(privacyPolicyY));
        expect(privacyPolicyY, lessThan(contactUsY));

        await tester.tap(rolesGuideTile);
        await tester.pump();
        await tester.tap(certificationTile);
        await tester.pump();
        await tester.tap(viewSourceTile);
        await tester.pump();

        expect(
          launchedUrls,
          equals([
            UrlUtils.volunteerRolesGuideUrl,
            UrlUtils.certificationCourseUrl,
            UrlUtils.githubRepositoryUrl,
          ]),
        );
      },
    );

    testWidgets(
      'tapping Contact Us displays feedback dialog with dev@robovolunteers.link and RoboVolunteers GitHub issues link',
      (tester) async {
        final launchedUrls = <String>[];
        final launchedEmails = <String>[];

        await pumpSettingsScreen(
          tester,
          onOpenUrl: (url) async {
            launchedUrls.add(url);
            return true;
          },
          onOpenEmail: (email) async {
            launchedEmails.add(email);
            return true;
          },
        );

        final contactUsTile = find.widgetWithText(ListTile, 'Contact Us');
        expect(contactUsTile, findsOneWidget);

        await tester.tap(contactUsTile);
        await tester.pumpAndSettle();

        final messageFinder = find.text(
          "If you've got feedback about RoboVolunteers feel free to get in touch!",
        );
        final emailFinder = find.text('dev@robovolunteers.link');
        final issuesTitleFinder = find.text('RoboVolunteers GitHub Issues');
        final issuesUrlFinder =
            find.text('https://github.com/FrogletApps/RoboVolunteers/issues');

        expect(messageFinder, findsOneWidget);
        expect(emailFinder, findsOneWidget);
        expect(issuesTitleFinder, findsOneWidget);
        expect(issuesUrlFinder, findsOneWidget);

        final messageY = tester.getTopLeft(messageFinder).dy;
        final emailY = tester.getTopLeft(emailFinder).dy;
        final issuesY = tester.getTopLeft(issuesTitleFinder).dy;

        expect(messageY, lessThan(emailY));
        expect(emailY, lessThan(issuesY));

        await tester.tap(emailFinder);
        await tester.pump();
        expect(launchedEmails, equals(['dev@robovolunteers.link']));

        await tester.tap(issuesTitleFinder);
        await tester.pump();
        expect(
          launchedUrls,
          equals(['https://github.com/FrogletApps/RoboVolunteers/issues']),
        );

        await tester.tap(find.widgetWithText(TextButton, 'Close'));
        await tester.pumpAndSettle();
        expect(messageFinder, findsNothing);
      },
    );

    testWidgets(
      'displays Current Version card with app & RoboAppsServer versions and copies sanitized debug info',
      (tester) async {
        String? copiedClipboardText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<dynamic, dynamic>;
            copiedClipboardText = args['text'] as String?;
          }
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        await pumpSettingsScreen(
          tester,
          overrideVersion: '2026.12.6+88',
          environment: AppEnvironment.test,
          httpClient: MockClient((request) async {
            if (request.url.path == '/api/version') {
              return http.Response(
                '{"server":"RoboApps Server (Test)","version":"v2026.12.3+1","environment":"test"}',
                200,
              );
            }
            return http.Response('Not Found', 404);
          }),
        );

        expect(find.text('Current Version'), findsOneWidget);
        expect(find.text('RoboVolunteers'), findsOneWidget);
        expect(find.text('v2026.12.6+88'), findsOneWidget);
        expect(find.text('RoboApps Server (Test)'), findsOneWidget);
        expect(find.text('v2026.12.3+1'), findsOneWidget);

        final copyButton = find.byKey(const ValueKey('copy_debug_info_button'));
        expect(copyButton, findsOneWidget);
        await tester.tap(copyButton);
        await tester.pumpAndSettle();

        expect(find.text('Debug info copied to clipboard'), findsOneWidget);
        expect(copiedClipboardText, isNotNull);
        expect(copiedClipboardText, contains('RoboVolunteers: v2026.12.6+88'));
        expect(copiedClipboardText, contains('App Environment: Test'));
        expect(copiedClipboardText, contains('Server: RoboApps Server (Test)'));
        expect(copiedClipboardText, contains('Server Version: v2026.12.3+1'));
        expect(
          copiedClipboardText,
          contains('Server URL: https://test.robovolunteers.link'),
        );
        expect(copiedClipboardText, contains('Server Environment: Test'));
      },
    );

    testWidgets(
      'falls back to /api/health when /api/version fails',
      (tester) async {
        await pumpSettingsScreen(
          tester,
          overrideVersion: '2026.12.6+88',
          httpClient: MockClient((request) async {
            if (request.url.path == '/api/version') {
              return http.Response('Not Found', 404);
            }
            if (request.url.path == '/api/health') {
              return http.Response(
                '{"status":"ok","server":"RoboApps Server","version":"v2026.12.3+2"}',
                200,
              );
            }
            return http.Response('Not Found', 404);
          }),
        );

        expect(find.text('RoboApps Server'), findsOneWidget);
        expect(find.text('v2026.12.3+2'), findsOneWidget);
      },
    );

    testWidgets(
      'shows Unavailable when server is unreachable',
      (tester) async {
        await pumpSettingsScreen(
          tester,
          overrideVersion: '2026.12.6+88',
          httpClient: MockClient((_) async => http.Response('Server Error', 500)),
        );

        expect(find.text('RoboApps Server'), findsOneWidget);
        expect(find.text('Unavailable'), findsOneWidget);
      },
    );

    testWidgets(
      'Current Version card lays out cleanly on narrow screens without overflow and Privacy Policy tile opens PrivacyPolicyScreen',
      (tester) async {
        await pumpSettingsScreen(
          tester,
          surfaceSize: const Size(320, 1600),
          overrideVersion: '2026.12.6+88',
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Current Version'), findsOneWidget);
        expect(find.text('v2026.12.6+88'), findsOneWidget);

        final privacyTile = find.widgetWithText(ListTile, 'Privacy Policy');
        expect(privacyTile, findsOneWidget);
        await tester.ensureVisible(privacyTile);
        await tester.pumpAndSettle();
        await tester.tap(privacyTile);
        await tester.pumpAndSettle();

        expect(find.byType(PrivacyPolicyScreen), findsOneWidget);
        expect(
          find.textContaining('RoboVolunteers Privacy Policy'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'navigates to ChangeLogScreen when Change Log tile is tapped',
      (tester) async {
        await pumpSettingsScreen(
          tester,
          overrideVersion: '2026.12.6+60',
        );

        final changelogTile = find.widgetWithText(ListTile, 'Change Log');
        expect(changelogTile, findsOneWidget);
        await tester.ensureVisible(changelogTile);
        await tester.pumpAndSettle();
        await tester.tap(changelogTile);
        await tester.runAsync(() async {
          await Future.delayed(const Duration(milliseconds: 100));
        });
        await tester.pumpAndSettle();

        expect(find.byType(ChangeLogScreen), findsOneWidget);
        expect(find.text('Release History'), findsOneWidget);
        expect(find.text('2026.12.6+60'), findsOneWidget);
      },
    );
  });
}
