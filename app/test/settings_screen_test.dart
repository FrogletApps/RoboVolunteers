import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robovolunteers/core/theme/theme_controller.dart';
import 'package:robovolunteers/core/utils/url_utils.dart';
import 'package:robovolunteers/features/auth_invites/services/auth_service.dart';
import 'package:robovolunteers/features/auth_invites/state/auth_provider.dart';
import 'package:robovolunteers/features/profile/models/volunteer_model.dart';
import 'package:robovolunteers/features/settings/screens/settings_screen.dart';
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
  }) async {
    tester.view.physicalSize = const Size(800, 1600);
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

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authBackendProvider.overrideWithValue(authBackend),
        ],
        child: MaterialApp(
          home: SettingsScreen(
            onOpenUrl: onOpenUrl,
            onOpenEmail: onOpenEmail,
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
        final viewSourceTile =
            find.widgetWithText(ListTile, 'View Source on GitHub');
        final contactUsTile = find.widgetWithText(ListTile, 'Contact Us');

        expect(aboutVolunteeringFinder, findsOneWidget);
        expect(rolesGuideTile, findsOneWidget);
        expect(certificationTile, findsOneWidget);
        expect(aboutAppFinder, findsOneWidget);
        expect(viewSourceTile, findsOneWidget);
        expect(contactUsTile, findsOneWidget);

        final aboutVolunteeringY =
            tester.getTopLeft(aboutVolunteeringFinder).dy;
        final rolesGuideY = tester.getTopLeft(rolesGuideTile).dy;
        final certificationY = tester.getTopLeft(certificationTile).dy;
        final aboutAppY = tester.getTopLeft(aboutAppFinder).dy;
        final viewSourceY = tester.getTopLeft(viewSourceTile).dy;
        final contactUsY = tester.getTopLeft(contactUsTile).dy;

        expect(aboutVolunteeringY, lessThan(rolesGuideY));
        expect(rolesGuideY, lessThan(certificationY));
        expect(certificationY, lessThan(aboutAppY));
        expect(aboutAppY, lessThan(viewSourceY));
        expect(viewSourceY, lessThan(contactUsY));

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
  });
}
