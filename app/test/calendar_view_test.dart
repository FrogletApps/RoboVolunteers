import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:robovolunteers/features/auth_invites/services/auth_service.dart';
import 'package:robovolunteers/features/auth_invites/services/otp_auth_api_client.dart';
import 'package:robovolunteers/features/auth_invites/state/auth_provider.dart';
import 'package:robovolunteers/features/events/models/event_model.dart';
import 'package:robovolunteers/features/events/services/vex_events_service.dart';
import 'package:robovolunteers/features/events/state/events_provider.dart';
import 'package:robovolunteers/features/events/utils/calendar_utils.dart';
import 'package:robovolunteers/features/profile/models/volunteer_model.dart';
import 'package:robovolunteers/features/volunteering/models/signup_model.dart';
import 'package:robovolunteers/features/volunteering/screens/event_roster_screen.dart';
import 'package:robovolunteers/features/volunteering/services/volunteer_repository.dart';
import 'package:robovolunteers/features/volunteering/state/volunteering_provider.dart';
import 'package:robovolunteers/main.dart';

void main() {
  group('Calendar Utilities Unit Tests', () {
    test('tryParseEventCalendarDate extracts calendar dates without timezone shift',
        () {
      expect(
        tryParseEventCalendarDate('2026-12-19T00:00:00Z'),
        equals(DateTime.utc(2026, 12, 19)),
      );
      expect(
        tryParseEventCalendarDate('2026-12-19T23:30:00-08:00'),
        equals(DateTime.utc(2026, 12, 19)),
      );
      expect(
        tryParseEventCalendarDate('2027-01-10'),
        equals(DateTime.utc(2027, 1, 10)),
      );
      expect(tryParseEventCalendarDate(''), isNull);
      expect(tryParseEventCalendarDate(null), isNull);
      expect(tryParseEventCalendarDate('not-a-date'), isNull);
    });

    test('resolveEventDateSpan normalizes single-day, multi-day, and inverted dates',
        () {
      const multiDay = EventModel(
        sku: 'RE-V5RC-26-9102',
        name: 'UK Nationals',
        program: 'V5RC',
        season: '2026-2027',
        startDate: '2026-12-18T09:00:00Z',
        endDate: '2026-12-20T17:00:00Z',
      );
      final span = resolveEventDateSpan(multiDay)!;
      expect(span.start, equals(DateTime.utc(2026, 12, 18)));
      expect(span.end, equals(DateTime.utc(2026, 12, 20)));
      expect(span.durationDays, equals(3));
      expect(span.occursOn(DateTime(2026, 12, 19, 15, 30)), isTrue);
      expect(span.occursOn(DateTime(2026, 12, 21)), isFalse);

      const inverted = EventModel(
        sku: 'RE-VIQRC-26-1000',
        name: 'Malformed End Date Event',
        program: 'VIQRC',
        season: '2026-2027',
        startDate: '2026-12-12',
        endDate: '2026-12-10',
      );
      final invertedSpan = resolveEventDateSpan(inverted)!;
      expect(invertedSpan.start, equals(DateTime.utc(2026, 12, 12)));
      expect(invertedSpan.end, equals(DateTime.utc(2026, 12, 12)));
      expect(invertedSpan.durationDays, equals(1));
    });

    test('buildMonthGrid produces Monday-first weeks with zero DST gaps', () {
      // December 2026: 1 Dec is Tuesday -> grid starts Monday 30 Nov, ends Sunday 3 Jan (5 weeks)
      final decGrid = buildMonthGrid(DateTime(2026, 12, 6));
      expect(decGrid.weeks.length, equals(5));
      expect(decGrid.gridStart, equals(DateTime.utc(2026, 11, 30)));
      expect(decGrid.gridEnd, equals(DateTime.utc(2027, 1, 3)));
      for (final week in decGrid.weeks) {
        expect(week.length, equals(7));
        expect(week.first.weekday, equals(DateTime.monday));
        expect(week.last.weekday, equals(DateTime.sunday));
      }

      // October 2026 (UK BST -> GMT clock change on Sunday 25 Oct 2026)
      final octGrid = buildMonthGrid(DateTime(2026, 10, 1));
      final flattened = octGrid.weeks.expand((w) => w).toList();
      for (var i = 1; i < flattened.length; i++) {
        expect(
          flattened[i].difference(flattened[i - 1]).inDays,
          equals(1),
        );
      }
    });

    test('layoutWeekEvents assigns multi-day lanes, continuations, and overflow counts',
        () {
      // Week of Mon 14 Dec 2026 .. Sun 20 Dec 2026
      final decGrid = buildMonthGrid(DateTime.utc(2026, 12, 1));
      final week = decGrid.weeks[2]; // 2026-12-14 .. 2026-12-20
      expect(week.first, equals(DateTime.utc(2026, 12, 14)));
      expect(week.last, equals(DateTime.utc(2026, 12, 20)));

      final events = [
        const EventModel(
          sku: 'RE-V5RC-26-0001',
          name: 'Weekend Nationals',
          program: 'V5RC',
          season: '2026-2027',
          startDate: '2026-12-18',
          endDate: '2026-12-21', // Continues into next week!
        ),
        const EventModel(
          sku: 'RE-VIQRC-26-0002',
          name: 'Saturday London IQ',
          program: 'VIQRC',
          season: '2026-2027',
          startDate: '2026-12-19',
          endDate: '2026-12-19',
        ),
        const EventModel(
          sku: 'RE-V5RC-26-0003',
          name: 'Saturday Midlands V5',
          program: 'V5RC',
          season: '2026-2027',
          startDate: '2026-12-19',
          endDate: '2026-12-19',
        ),
        const EventModel(
          sku: 'RE-VEXU-26-0004',
          name: 'Saturday Bristol VEX U',
          program: 'VEX U',
          season: '2026-2027',
          startDate: '2026-12-19',
          endDate: '2026-12-19',
        ),
      ];

      final spans = resolveEventDateSpans(events);
      final layout = layoutWeekEvents(
        weekDays: week,
        spans: spans,
        maxVisibleLanes: 3,
      );

      expect(layout.visibleSegments.length, equals(3));
      expect(layout.visibleLaneCount, equals(3));

      // Multi-day event starts Fri (col 4) through Sun (col 6) in lane 0 and continues after
      final nationalsSeg = layout.visibleSegments
          .firstWhere((s) => s.event.sku == 'RE-V5RC-26-0001');
      expect(nationalsSeg.startCol, equals(4));
      expect(nationalsSeg.endCol, equals(6));
      expect(nationalsSeg.spanColumns, equals(3));
      expect(nationalsSeg.lane, equals(0));
      expect(nationalsSeg.continuesBefore, isFalse);
      expect(nationalsSeg.continuesAfter, isTrue);

      // Saturday (col 5) has 4 events total -> 3 visible + 1 overflow
      expect(layout.overflowCountByCol[5], equals(1));
      expect(layout.overflowCountByCol[4], equals(0));
      expect(layout.overflowCountByCol[6], equals(0));
    });

    test('findNearestEventMonth and resolveDefaultSelectedDay pick intuitive targets',
        () {
      final spans = resolveEventDateSpans([
        const EventModel(
          sku: 'RE-V5RC-27-0100',
          name: 'January Qualifier',
          program: 'V5RC',
          season: '2026-2027',
          startDate: '2027-01-16',
          endDate: '2027-01-17',
        ),
        const EventModel(
          sku: 'RE-VIQRC-27-0200',
          name: 'March Qualifier',
          program: 'VIQRC',
          season: '2026-2027',
          startDate: '2027-03-07',
          endDate: '2027-03-07',
        ),
      ]);

      expect(
        findNearestEventMonth(spans, DateTime.utc(2026, 12, 1)),
        equals(DateTime.utc(2027, 1, 1)),
      );
      expect(
        findNearestEventMonth(spans, DateTime.utc(2027, 5, 1)),
        equals(DateTime.utc(2027, 3, 1)),
      );

      expect(
        resolveDefaultSelectedDay(
          visibleMonth: DateTime.utc(2027, 1, 1),
          spans: spans,
          today: DateTime.utc(2026, 12, 6),
        ),
        equals(DateTime.utc(2027, 1, 16)),
      );
    });
  });

  group('EventsCalendarView & Routing Widget Tests', () {
    const fixedToday = AuthSession(
      uid: 'vol-alex-turner',
      email: 'alex.turner@example.org',
    );
    const alexVolunteer = VolunteerModel(
      id: 'vol-alex-turner',
      name: 'Alex Turner',
      email: 'alex.turner@example.org',
      qualifications: ['head_ref', 'ref'],
      forwardingAddress: 'vol-alex102@volunteer.roboref.app',
    );

    final fixedClockDate = DateTime(2026, 12, 6, 12, 0);

    MockClient buildCalendarMockClient() {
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
        {
          'id': 54103,
          'sku': 'RE-V5RC-26-7734',
          'name': 'Midlands Winter V5RC Regional Qualifier',
          'program': {'id': 1, 'code': 'V5RC'},
          'season': {'id': 204, 'name': '2026-2027'},
          'start': '2026-12-19T09:00:00Z',
          'end': '2026-12-19T17:00:00Z',
          'location': {
            'venue': 'University of Warwick Sports Hub',
            'city': 'Coventry',
            'region': 'Midlands',
            'country': 'United Kingdom',
          },
        },
        {
          'id': 54104,
          'sku': 'RE-VIQRC-26-6643',
          'name': 'Manchester North West VIQRC Scrimmage',
          'program': {'id': 41, 'code': 'VIQRC'},
          'season': {'id': 203, 'name': '2026-2027'},
          'start': '2026-12-19T09:00:00Z',
          'end': '2026-12-19T17:00:00Z',
          'location': {
            'venue': 'Manchester Central',
            'city': 'Manchester',
            'region': 'North West',
            'country': 'United Kingdom',
          },
        },
        {
          'id': 54105,
          'sku': 'RE-V5RC-26-6644',
          'name': 'Yorkshire Robotics Open Qualifier',
          'program': {'id': 1, 'code': 'V5RC'},
          'season': {'id': 204, 'name': '2026-2027'},
          'start': '2026-12-19T09:00:00Z',
          'end': '2026-12-19T17:00:00Z',
          'location': {
            'venue': 'York Barbican',
            'city': 'York',
            'region': 'Yorkshire and the Humber',
            'country': 'United Kingdom',
          },
        },
        {
          'id': 54106,
          'sku': 'RE-VEXU-27-5512',
          'name': 'UK & Ireland VEX U University Invitational',
          'program': {'id': 4, 'code': 'VEX U'},
          'season': {'id': 205, 'name': '2026-2027'},
          'start': '2027-01-16T09:00:00Z',
          'end': '2027-01-17T17:00:00Z',
          'location': {
            'venue': 'Imperial College London',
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

    List<String> captureReportedBrowserLocations() {
      final locations = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.navigation, (call) async {
        if (call.method == 'routeInformationUpdated') {
          final args = call.arguments as Map<dynamic, dynamic>;
          final value = (args['uri'] ?? args['location']) as String?;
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

    testWidgets(
        'Wide screen toggles List <-> Calendar, renders multi-day spanning bars and +N more overflow, navigates to roster, and jumps to filtered months',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final reportedUrls = captureReportedBrowserLocations();
      final authBackend = InMemoryAuthBackend(
        initialSession: fixedToday,
        initialProfile: alexVolunteer,
      );
      addTearDown(authBackend.dispose);

      final signupStore = InMemorySignupStore(
        initialSignups: [
          EventSignupModel(
            id: 'RE-V5RC-26-9102_vol-alex-turner',
            sku: 'RE-V5RC-26-9102',
            volunteerId: alexVolunteer.id,
            volunteerName: alexVolunteer.name,
            status: SignupStatus.confirmed,
            offeredRoles: const ['head_ref'],
            updatedAt: DateTime(2026, 12, 1),
          ),
        ],
      );

      final mockClient = buildCalendarMockClient();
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
            signupStoreProvider.overrideWithValue(signupStore),
            vexEventsServiceProvider.overrideWithValue(
              VexEventsService(client: mockClient),
            ),
          ],
          child: const RoboVolunteersApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Starts on List view at '/'
      expect(find.byKey(const Key('events_view_mode_selector')), findsOneWidget);
      expect(find.byKey(const Key('calendar_wide_month_grid')), findsNothing);
      expect(reportedUrls.last, equals('/'));

      // Switch to Calendar view -> updates URL to /calendar and renders December 2026 wide grid
      await tester.tap(find.text('Calendar'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('calendar_wide_month_grid')), findsOneWidget);
      expect(find.byKey(const Key('calendar_month_title')), findsOneWidget);
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('5 events'), findsOneWidget);
      expect(reportedUrls.last, equals('/calendar'));

      // Verify 3-day UK Nationals bar spans 3 columns (Fri 18 Dec - Sun 20 Dec, week index 2)
      final singleCellWidth = tester
          .getSize(find.byKey(const Key('calendar_day_2026-12-18')))
          .width;
      final nationalsBarFinder =
          find.byKey(const Key('calendar_event_bar_RE-V5RC-26-9102_w2'));
      expect(nationalsBarFinder, findsOneWidget);
      final nationalsBarWidth = tester.getSize(nationalsBarFinder).width;
      expect(nationalsBarWidth, greaterThan(singleCellWidth * 2.5));

      // Saturday 19 Dec has 4 overlapping events -> shows '+1 more' pill
      final moreFinder = find.byKey(const Key('calendar_more_2026-12-19'));
      expect(moreFinder, findsOneWidget);
      expect(find.text('+1 more'), findsOneWidget);

      // Tap '+1 more' -> expands selected-day details panel showing all 4 Saturday events
      await tester.tap(moreFinder);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('calendar_selected_day_section')),
        findsOneWidget,
      );
      expect(
        find.text('Sat, 19 Dec 2026 • 4 Events'),
        findsOneWidget,
      );
      expect(find.text('Yorkshire Robotics Open Qualifier'), findsOneWidget);

      // Dismiss selected-day details panel
      await tester.tap(
        find.byKey(const Key('calendar_clear_selected_day_button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('calendar_selected_day_section')),
        findsNothing,
      );

      // Filter by VEX U while viewing December 2026 -> shows Jump to January 2027 banner
      await tester.tap(find.widgetWithText(FilterChip, 'VEX U'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('calendar_jump_to_events_banner')),
        findsOneWidget,
      );
      expect(
        find.text('No matching events in December 2026.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('calendar_jump_to_events_button')));
      await tester.pumpAndSettle();

      expect(find.text('January 2027'), findsOneWidget);
      expect(
        find.text('UK & Ireland VEX U University Invitational'),
        findsOneWidget,
      );

      // Tap the VEX U event bar -> opens EventRosterScreen and updates URL to /event/RE-VEXU-27-5512
      await tester.tap(
        find.byKey(const Key('calendar_event_bar_RE-VEXU-27-5512_w2')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(EventRosterScreen), findsOneWidget);
      expect(reportedUrls.last, equals('/event/RE-VEXU-27-5512'));

      // Navigate back -> preserves January 2027 in Calendar view and restores URL to /calendar
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('calendar_wide_month_grid')), findsOneWidget);
      expect(find.text('January 2027'), findsOneWidget);
      expect(reportedUrls.last, equals('/calendar'));

      // Clear filters & tap Today -> returns to December 2026 showing all 5 December events
      await tester.tap(find.byKey(const Key('clear_filters_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('calendar_today_button')));
      await tester.pumpAndSettle();

      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('5 events'), findsOneWidget);

      // Switch back to List view -> updates URL back to /
      await tester.tap(find.text('List'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('calendar_wide_month_grid')), findsNothing);
      expect(reportedUrls.last, equals('/'));
    });

    testWidgets(
        'Mobile compact screen opens /calendar route directly, shows dot indicators, and updates selected-day cards on tap',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(430, 920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final reportedUrls = captureReportedBrowserLocations();
      final authBackend = InMemoryAuthBackend(
        initialSession: fixedToday,
        initialProfile: alexVolunteer,
      );
      addTearDown(authBackend.dispose);

      final mockClient = buildCalendarMockClient();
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
            signupStoreProvider.overrideWithValue(InMemorySignupStore()),
            vexEventsServiceProvider.overrideWithValue(
              VexEventsService(client: mockClient),
            ),
          ],
          child: const RoboVolunteersApp(initialRoute: '/calendar'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('calendar_compact_month_grid')),
        findsOneWidget,
      );
      expect(reportedUrls.last, equals('/calendar'));

      // Default selected day on 6 Dec 2026 auto-picks next upcoming event day (Sun 13 Dec 2026)
      expect(
        find.text('Sun, 13 Dec 2026 • 1 Event'),
        findsOneWidget,
      );
      expect(
        find.text('London South VEX IQ Robotics Challenge'),
        findsOneWidget,
      );

      // Tap Fri 18 Dec 2026 -> switches card below to UK Nationals
      await tester.tap(find.byKey(const Key('calendar_day_2026-12-18')));
      await tester.pumpAndSettle();

      expect(
        find.text('Fri, 18 Dec 2026 • 1 Event'),
        findsOneWidget,
      );
      expect(
        find.text('UK VEX V5RC National Championship 2026-2027'),
        findsOneWidget,
      );

      // Tap an empty day (Mon 7 Dec 2026) -> shows empty day message
      await tester.tap(find.byKey(const Key('calendar_day_2026-12-07')));
      await tester.pumpAndSettle();

      expect(
        find.text('Mon, 7 Dec 2026 • 0 Events'),
        findsOneWidget,
      );
      expect(
        find.text('No events scheduled on Mon, 7 Dec 2026.'),
        findsOneWidget,
      );

      // Switch to Profile tab and back to Events tab -> preserves Calendar mode & /calendar URL
      await tester.tap(find.byKey(const Key('nav_destination_profile')));
      await tester.pumpAndSettle();
      expect(reportedUrls.last, equals('/profile'));

      await tester.tap(find.byKey(const Key('nav_destination_events')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('calendar_compact_month_grid')),
        findsOneWidget,
      );
      expect(reportedUrls.last, equals('/calendar'));
    });
  });
}
