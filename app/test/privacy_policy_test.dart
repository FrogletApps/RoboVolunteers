import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robovolunteers/features/auth_invites/services/auth_service.dart';
import 'package:robovolunteers/features/auth_invites/services/otp_auth_api_client.dart';
import 'package:robovolunteers/features/auth_invites/state/auth_provider.dart';
import 'package:robovolunteers/features/events/services/vex_events_service.dart';
import 'package:robovolunteers/features/events/state/events_provider.dart';
import 'package:robovolunteers/features/settings/screens/privacy_policy_screen.dart';
import 'package:robovolunteers/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Single Privacy Policy Source of Truth Tests', () {
    test('app/assets/privacy.md exists as the sole copy of the policy', () {
      final file = File('assets/privacy.md');
      expect(
        file.existsSync(),
        isTrue,
        reason: 'assets/privacy.md must exist as the single privacy policy file',
      );

      // Verify no duplicate privacy policy files exist elsewhere
      expect(File('../documents/privacy.md').existsSync(), isFalse);
      expect(File('web/privacy.html').existsSync(), isFalse);
      expect(Directory('web/privacy').existsSync(), isFalse);

      final content = file.readAsStringSync();
      expect(content, contains('RoboVolunteers Privacy Policy'));
      expect(content, contains('Invite-Only Authentication'));
      expect(content, contains('Cloud Firestore'));
      expect(content, contains('volunteer_private/{uid}'));
      expect(content, contains('Global Robotics & Science Foundation'));
      expect(content, contains('dev@robovolunteers.link'));
      expect(
        content,
        contains('https://github.com/FrogletApps/RoboVolunteers/issues'),
      );
    });
  });

  group('PrivacyPolicyScreen Widget Tests', () {
    testWidgets('renders privacy content from single asset and handles web links', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final launchedUrls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: PrivacyPolicyScreen(
            onOpenUrl: (url) async {
              launchedUrls.add(url);
              return true;
            },
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Privacy Policy'), findsWidgets);
      expect(
        find.textContaining('Invite-Only Authentication'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Global Robotics & Science Foundation'),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(
        find.text('View on robovolunteers.link/privacy'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      final webButton = find.text('View on robovolunteers.link/privacy');
      expect(webButton, findsOneWidget);
      await tester.tap(webButton);
      await tester.pump();
      expect(launchedUrls, equals(['https://robovolunteers.link/privacy']));
    });

    testWidgets('shows error and retry button when asset cannot be loaded', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: PrivacyPolicyScreen(
            privacyAssetPath: 'assets/does_not_exist.md',
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Unable to load privacy policy'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Retry'), findsOneWidget);
    });
  });

  group('Public /privacy Route & Login Link', () {
    testWidgets('unauthenticated user can open /privacy directly without LoginScreen gate', (tester) async {
      final authBackend = InMemoryAuthBackend();
      addTearDown(authBackend.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authBackendProvider.overrideWithValue(authBackend),
            otpAuthApiClientProvider.overrideWithValue(
              OtpAuthApiClient(
                httpClient: MockClient((_) async => http.Response('', 404)),
              ),
            ),
            vexEventsServiceProvider.overrideWithValue(
              VexEventsService(
                client: MockClient((_) async => http.Response('{"data":[]}', 200)),
              ),
            ),
          ],
          child: const RoboVolunteersApp(initialRoute: '/privacy'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(PrivacyPolicyScreen), findsOneWidget);
      expect(find.textContaining('RoboVolunteers Privacy Policy'), findsOneWidget);
    });

    testWidgets('LoginScreen displays Privacy Policy button that opens PrivacyPolicyScreen', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final authBackend = InMemoryAuthBackend();
      addTearDown(authBackend.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authBackendProvider.overrideWithValue(authBackend),
            otpAuthApiClientProvider.overrideWithValue(
              OtpAuthApiClient(
                httpClient: MockClient((_) async => http.Response('', 404)),
              ),
            ),
          ],
          child: const RoboVolunteersApp(initialRoute: '/login'),
        ),
      );
      await tester.pumpAndSettle();

      final privacyButton = find.byKey(const Key('login_privacy_policy_button'));
      expect(privacyButton, findsOneWidget);

      await tester.tap(privacyButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(PrivacyPolicyScreen), findsOneWidget);
      expect(find.textContaining('RoboVolunteers Privacy Policy'), findsOneWidget);
    });
  });
}
