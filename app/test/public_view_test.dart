import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robovolunteers/features/auth_invites/screens/login_screen.dart';
import 'package:robovolunteers/features/auth_invites/services/auth_service.dart';
import 'package:robovolunteers/features/auth_invites/services/otp_auth_api_client.dart';
import 'package:robovolunteers/features/auth_invites/state/auth_provider.dart';
import 'package:robovolunteers/features/events/screens/events_list_screen.dart';
import 'package:robovolunteers/features/events/screens/public_events_screen.dart';
import 'package:robovolunteers/features/events/services/ical_export_service.dart';
import 'package:robovolunteers/features/events/services/vex_events_service.dart';
import 'package:robovolunteers/features/events/state/events_provider.dart';
import 'package:robovolunteers/features/navigation/screens/main_navigation_screen.dart';
import 'package:robovolunteers/features/profile/models/volunteer_model.dart';
import 'package:robovolunteers/features/volunteering/models/signup_model.dart';
import 'package:robovolunteers/features/volunteering/screens/event_roster_screen.dart';
import 'package:robovolunteers/features/volunteering/services/volunteer_repository.dart';
import 'package:robovolunteers/features/volunteering/state/volunteering_provider.dart';
import 'package:robovolunteers/main.dart';

class _CapturedIcalSave {
  final String fileName;
  final String content;

  const _CapturedIcalSave({
    required this.fileName,
    required this.content,
  });
}

/// Spy wrapper around [InMemorySignupStore] that tracks all read operations to
/// prove unauthenticated views never query volunteer/attendance data.
class _SpySignupStore implements SignupStore {
  final InMemorySignupStore _inner;
  int readCount = 0;

  _SpySignupStore(this._inner);

  @override
  Future<List<EventSignupModel>> getSignupsForEvent(String cleanSku) {
    readCount++;
    return _inner.getSignupsForEvent(cleanSku);
  }

  @override
  Future<EventSignupModel?> getUserSignupForEvent({
    required String cleanSku,
    required String volunteerId,
  }) {
    readCount++;
    return _inner.getUserSignupForEvent(
      cleanSku: cleanSku,
      volunteerId: volunteerId,
    );
  }

  @override
  Future<List<EventSignupModel>> getSignupsForVolunteer(String volunteerId) {
    readCount++;
    return _inner.getSignupsForVolunteer(volunteerId);
  }

  @override
  Future<EventSignupModel> upsertSignup(EventSignupModel signup) =>
      _inner.upsertSignup(signup);

  @override
  Future<bool> deleteSignup({
    required String cleanSku,
    required String volunteerId,
  }) =>
      _inner.deleteSignup(cleanSku: cleanSku, volunteerId: volunteerId);
}

void main() {
  final fixedClockDate = DateTime(2026, 12, 6, 12, 0);

  MockClient buildMockEventsClient() {
    final fixtures = [
      {
        'id': 54101,
        'sku': 'RE-V5RC-26-9102',
        'name': 'UK VEX V5RC National Championship 2026-2027',
        'program': {'id': 1, 'code': 'V5RC'},
        'season': {'id': 204, 'name': '2026-2027'},
        'start': '2026-12-18T09:00:00Z',
        'end': '2026-12-20T17:00:00Z',
        'location': {
          'venue': 'Telford International Centre',
          'city': 'Telford',
          'region': 'Midlands',
          'country': 'United Kingdom',
        },
      },
      {
        'id': 54102,
        'sku': 'RE-VIQRC-26-8821',
        'name': 'London South VEX IQ Robotics Challenge',
        'program': {'id': 41, 'code': 'VIQRC'},
        'season': {'id': 203, 'name': '2026-2027'},
        'start': '2026-12-13T09:00:00Z',
        'end': '2026-12-13T17:00:00Z',
        'location': {
          'venue': 'Queen Elizabeth Olympic Park',
          'city': 'London',
          'region': 'Greater London',
          'country': 'United Kingdom',
        },
      },
    ];

    return MockClient((request) async {
      final skuFilters = request.url.queryParametersAll['sku[]'] ?? const [];
      final programFilters =
          request.url.queryParametersAll['program[]'] ?? const [];

      final matched = fixtures.where((item) {
        if (skuFilters.isNotEmpty && !skuFilters.contains(item['sku'])) {
          return false;
        }
        if (programFilters.isNotEmpty) {
          final prog = item['program'] as Map<String, dynamic>;
          if (!programFilters.contains(prog['id'].toString())) {
            return false;
          }
        }
        return true;
      }).toList();

      return http.Response(jsonEncode({'data': matched}), 200);
    });
  }

  _SpySignupStore buildSeededSpySignupStore() {
    return _SpySignupStore(
      InMemorySignupStore(
        initialSignups: [
          EventSignupModel(
            id: 'RE-V5RC-26-9102_vol-alex',
            sku: 'RE-V5RC-26-9102',
            volunteerId: 'vol-alex',
            volunteerName: 'Alex Turner',
            status: SignupStatus.confirmed,
            offeredRoles: const ['head_ref'],
            notes: 'Bringing field tools',
            updatedAt: DateTime(2026, 12, 1),
          ),
          EventSignupModel(
            id: 'RE-V5RC-26-9102_vol-sarah',
            sku: 'RE-V5RC-26-9102',
            volunteerId: 'vol-sarah',
            volunteerName: 'Sarah Jenkins',
            status: SignupStatus.available,
            offeredRoles: const ['judge_advisor'],
            updatedAt: DateTime(2026, 12, 2),
          ),
        ],
      ),
    );
  }

  (IcalExportService, List<_CapturedIcalSave>) createCapturedExportService() {
    final saves = <_CapturedIcalSave>[];
    final service = IcalExportService(
      clock: () => fixedClockDate,
      saver: ({required String fileName, required String content}) async {
        saves.add(_CapturedIcalSave(fileName: fileName, content: content));
        return const IcalSaveResult(outcome: IcalExportOutcome.downloaded);
      },
    );
    return (service, saves);
  }

  List<String> captureReportedBrowserLocations() {
    final locations = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.navigation, (call) async {
      if (call.method == 'routeInformationUpdated') {
        final args = call.arguments as Map<dynamic, dynamic>;
        final uri = args['uri'] as String?;
        final location = args['location'] as String?;
        final value = uri ?? location;
        if (value != null) {
          locations.add(value);
        }
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.navigation, null);
    });
    return locations;
  }

  group('Non-Logged-In Public Events View', () {
    testWidgets(
      'Shows public events with individual .ics export, Sign In button, and zero volunteer/attendance info or reads',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1100, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final authBackend = InMemoryAuthBackend();
        addTearDown(authBackend.dispose);
        final spySignupStore = buildSeededSpySignupStore();
        final (exportService, saves) = createCapturedExportService();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              calendarClockProvider.overrideWithValue(() => fixedClockDate),
              authBackendProvider.overrideWithValue(authBackend),
              otpAuthApiClientProvider.overrideWithValue(
                OtpAuthApiClient(
                  httpClient: MockClient((_) async => http.Response('', 404)),
                ),
              ),
              signupStoreProvider.overrideWithValue(spySignupStore),
              vexEventsServiceProvider.overrideWithValue(
                VexEventsService(client: buildMockEventsClient()),
              ),
              icalExportServiceProvider.overrideWithValue(exportService),
            ],
            child: const RoboVolunteersApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Renders public view shell with Sign In option and no bottom navigation
        expect(find.byType(PublicEventsScreen), findsOneWidget);
        expect(find.byType(EventsListScreen), findsOneWidget);
        expect(find.byKey(const Key('public_login_button')), findsOneWidget);
        expect(find.text('Sign In'), findsOneWidget);
        expect(find.byKey(const Key('main_bottom_navigation_bar')), findsNothing);

        // Displays public event details
        expect(
          find.text('UK VEX V5RC National Championship 2026-2027'),
          findsOneWidget,
        );
        expect(
          find.text('London South VEX IQ Robotics Challenge'),
          findsOneWidget,
        );
        expect(find.text('RE-V5RC-26-9102'), findsOneWidget);

        // Hides all volunteer details, attendance counts, roster CTAs, and signup filters
        expect(find.textContaining('Confirmed'), findsNothing);
        expect(find.textContaining('Available'), findsNothing);
        expect(find.text('View Roster'), findsNothing);
        expect(find.text('Loading volunteers...'), findsNothing);
        expect(find.text('My Events'), findsNothing);
        expect(find.text('Alex Turner'), findsNothing);
        expect(find.text('Sarah Jenkins'), findsNothing);
        expect(find.byKey(const Key('filter_group_signup_status')), findsNothing);
        expect(find.byKey(const Key('events_export_ical_button')), findsNothing);

        // Tapping an event card does NOT open EventRosterScreen
        await tester.tap(
          find.text('UK VEX V5RC National Championship 2026-2027'),
        );
        await tester.pumpAndSettle();
        expect(find.byType(EventRosterScreen), findsNothing);
        expect(find.byType(PublicEventsScreen), findsOneWidget);

        // Filtering by program still works for non-logged-in users
        await tester.tap(find.widgetWithText(FilterChip, 'VEX IQ'));
        await tester.pumpAndSettle();
        expect(
          find.text('London South VEX IQ Robotics Challenge'),
          findsOneWidget,
        );
        expect(
          find.text('UK VEX V5RC National Championship 2026-2027'),
          findsNothing,
        );

        await tester.tap(find.byKey(const Key('clear_filters_button')));
        await tester.pumpAndSettle();
        expect(
          find.text('UK VEX V5RC National Championship 2026-2027'),
          findsOneWidget,
        );

        // Exporting an individual event produces a clean public .ics file
        final exportBtn =
            find.byKey(const Key('event_card_export_ical_RE-V5RC-26-9102'));
        expect(exportBtn, findsOneWidget);
        await tester.tap(exportBtn);
        await tester.pumpAndSettle();

        expect(saves.length, equals(1));
        expect(saves.first.fileName, equals('RE-V5RC-26-9102.ics'));
        final unfolded = saves.first.content.replaceAll('\r\n ', '');
        expect(unfolded, contains('BEGIN:VCALENDAR\r\n'));
        expect(
          unfolded,
          contains('SUMMARY:UK VEX V5RC National Championship 2026-2027\r\n'),
        );
        expect(unfolded, contains('DTSTART;VALUE=DATE:20261218\r\n'));
        expect(unfolded, contains('DTEND;VALUE=DATE:20261221\r\n'));
        expect(unfolded, isNot(contains('Your Status:')));
        expect(unfolded, isNot(contains('Your Roles:')));
        expect(unfolded, isNot(contains('Alex Turner')));
        expect(unfolded, isNot(contains('Sarah Jenkins')));
        expect(find.text('Exported RE-V5RC-26-9102.ics'), findsOneWidget);

        // Proves zero reads were ever issued against the signup store
        expect(spySignupStore.readCount, equals(0));
      },
    );

    testWidgets(
      'Calendar view works while non-logged-in, hides attendance legend/badges, and exports .ics from selected day',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1100, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final authBackend = InMemoryAuthBackend();
        addTearDown(authBackend.dispose);
        final spySignupStore = buildSeededSpySignupStore();
        final (exportService, saves) = createCapturedExportService();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              calendarClockProvider.overrideWithValue(() => fixedClockDate),
              authBackendProvider.overrideWithValue(authBackend),
              otpAuthApiClientProvider.overrideWithValue(
                OtpAuthApiClient(
                  httpClient: MockClient((_) async => http.Response('', 404)),
                ),
              ),
              signupStoreProvider.overrideWithValue(spySignupStore),
              vexEventsServiceProvider.overrideWithValue(
                VexEventsService(client: buildMockEventsClient()),
              ),
              icalExportServiceProvider.overrideWithValue(exportService),
            ],
            child: const RoboVolunteersApp(initialRoute: '/calendar'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(PublicEventsScreen), findsOneWidget);
        expect(find.byKey(const Key('calendar_wide_month_grid')), findsOneWidget);

        // Program legend is shown, but attendance legend items are hidden
        expect(find.text('VEX V5'), findsWidgets);
        expect(find.text('VEX IQ'), findsWidgets);
        expect(find.text('Confirmed'), findsNothing);
        expect(find.text('Available'), findsNothing);

        // Tapping an event bar opens the selected-day EventCard instead of EventRosterScreen
        await tester.tap(
          find.byKey(const Key('calendar_event_bar_RE-V5RC-26-9102_w2')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(EventRosterScreen), findsNothing);
        expect(
          find.byKey(const Key('calendar_selected_day_section')),
          findsOneWidget,
        );

        final exportBtn =
            find.byKey(const Key('event_card_export_ical_RE-V5RC-26-9102'));
        await tester.ensureVisible(exportBtn);
        await tester.pumpAndSettle();
        await tester.tap(exportBtn);
        await tester.pumpAndSettle();

        expect(saves.length, equals(1));
        expect(saves.first.fileName, equals('RE-V5RC-26-9102.ics'));
        expect(spySignupStore.readCount, equals(0));
      },
    );

    testWidgets(
      'Sign In button opens /login, Browse Events returns cleanly, and completing sign-in unlocks full authenticated view',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1100, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final reportedUrls = captureReportedBrowserLocations();
        const volunteerSession = AuthSession(
          uid: 'vol-alex',
          email: 'alex@example.org',
        );
        const volunteerProfile = VolunteerModel(
          id: 'vol-alex',
          name: 'Alex Turner',
          email: 'alex@example.org',
          qualifications: ['head_ref'],
          forwardingAddress: 'vol-alex@volunteer.roboref.app',
        );

        final authBackend = InMemoryAuthBackend();
        await authBackend.saveVolunteerProfile(
          volunteerSession,
          volunteerProfile,
        );
        addTearDown(authBackend.dispose);

        final spySignupStore = buildSeededSpySignupStore();
        final mockOtpClient = MockClient((request) async {
          if (request.url.path == '/api/auth/request-otp') {
            return http.Response(
              jsonEncode({
                'ok': true,
                'cooldownSeconds': 60,
                'message': '6-digit verification code sent.',
              }),
              200,
            );
          }
          if (request.url.path == '/api/auth/verify-otp') {
            return http.Response(
              jsonEncode({
                'ok': true,
                'uid': volunteerSession.uid,
                'email': volunteerSession.email,
                'customToken':
                    'test-token:${volunteerSession.uid}:${volunteerSession.email}',
              }),
              200,
            );
          }
          return http.Response('Not Found', 404);
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              calendarClockProvider.overrideWithValue(() => fixedClockDate),
              authBackendProvider.overrideWithValue(authBackend),
              otpAuthApiClientProvider
                  .overrideWithValue(OtpAuthApiClient(httpClient: mockOtpClient)),
              signupStoreProvider.overrideWithValue(spySignupStore),
              vexEventsServiceProvider.overrideWithValue(
                VexEventsService(client: buildMockEventsClient()),
              ),
            ],
            child: const RoboVolunteersApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(PublicEventsScreen), findsOneWidget);
        expect(spySignupStore.readCount, equals(0));

        // Tap Sign In -> navigates to /login
        await tester.tap(find.byKey(const Key('public_login_button')));
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(reportedUrls.last, equals('/login'));

        // Tap Browse Events -> returns to PublicEventsScreen at /
        await tester.tap(find.byKey(const Key('login_browse_events_button')));
        await tester.pumpAndSettle();
        expect(find.byType(PublicEventsScreen), findsOneWidget);
        expect(reportedUrls.last, equals('/'));

        // Tap Sign In again and complete OTP login
        await tester.tap(find.byKey(const Key('public_login_button')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('login_email_input')),
          volunteerSession.email,
        );
        await tester.tap(find.byKey(const Key('request_otp_button')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('otp_code_input')),
          '123456',
        );
        await tester.tap(find.byKey(const Key('verify_otp_button')));
        await tester.pumpAndSettle();

        // Automatically transitions to authenticated MainNavigationScreen with attendance visible
        expect(find.byType(MainNavigationScreen), findsOneWidget);
        expect(find.byType(PublicEventsScreen), findsNothing);
        expect(find.byType(LoginScreen), findsNothing);
        expect(reportedUrls.last, equals('/'));
        expect(find.text('1 Confirmed • 1 Available'), findsOneWidget);
        expect(find.text('View Roster'), findsWidgets);
        expect(spySignupStore.readCount, greaterThan(0));
      },
    );

    testWidgets(
      'Protected routes (/profile, /admin, /settings) remain gated behind LoginScreen and allow browsing public events',
      (WidgetTester tester) async {
        for (final route in ['/profile', '/admin', '/settings']) {
          final authBackend = InMemoryAuthBackend();
          addTearDown(authBackend.dispose);

          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey('scope_$route'),
              overrides: [
                calendarClockProvider.overrideWithValue(() => fixedClockDate),
                authBackendProvider.overrideWithValue(authBackend),
                otpAuthApiClientProvider.overrideWithValue(
                  OtpAuthApiClient(
                    httpClient: MockClient((_) async => http.Response('', 404)),
                  ),
                ),
                signupStoreProvider.overrideWithValue(buildSeededSpySignupStore()),
                vexEventsServiceProvider.overrideWithValue(
                  VexEventsService(client: buildMockEventsClient()),
                ),
              ],
              child: RoboVolunteersApp(
                key: ValueKey('app_$route'),
                initialRoute: route,
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.byType(LoginScreen),
            findsOneWidget,
            reason: 'Route $route must stay behind LoginScreen while signed out',
          );

          await tester.tap(find.byKey(const Key('login_browse_events_button')));
          await tester.pumpAndSettle();

          expect(find.byType(PublicEventsScreen), findsOneWidget);
        }
      },
    );

    testWidgets(
      'Renders cleanly without overflow on narrow 360px viewport in List and Calendar views',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final authBackend = InMemoryAuthBackend();
        addTearDown(authBackend.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              calendarClockProvider.overrideWithValue(() => fixedClockDate),
              authBackendProvider.overrideWithValue(authBackend),
              otpAuthApiClientProvider.overrideWithValue(
                OtpAuthApiClient(
                  httpClient: MockClient((_) async => http.Response('', 404)),
                ),
              ),
              signupStoreProvider.overrideWithValue(buildSeededSpySignupStore()),
              vexEventsServiceProvider.overrideWithValue(
                VexEventsService(client: buildMockEventsClient()),
              ),
            ],
            child: const RoboVolunteersApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('public_login_button')), findsOneWidget);

        // Switch to Calendar view on narrow 360px viewport
        await tester.tap(find.text('Calendar'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const Key('calendar_compact_month_grid')),
          findsOneWidget,
        );
      },
    );
  });
}
