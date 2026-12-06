import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robovolunteers/features/auth_invites/services/auth_service.dart';
import 'package:robovolunteers/features/auth_invites/services/otp_auth_api_client.dart';
import 'package:robovolunteers/features/auth_invites/state/auth_provider.dart';
import 'package:robovolunteers/features/events/models/event_model.dart';
import 'package:robovolunteers/features/events/services/ical_export_service.dart';
import 'package:robovolunteers/features/events/services/vex_events_service.dart';
import 'package:robovolunteers/features/events/state/events_provider.dart';
import 'package:robovolunteers/features/events/utils/ical_utils.dart';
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

void main() {
  group('iCalendar (RFC 5545) Unit Tests', () {
    test('single-day event emits exclusive DTEND and handles year rollover', () {
      const event = EventModel(
        sku: 'RE-V5RC-26-1001',
        name: 'New Year Eve Scrimmage',
        program: 'V5RC',
        season: '2026-2027',
        startDate: '2026-12-31T09:00:00Z',
        endDate: '2026-12-31T17:00:00Z',
        venue: 'City Hall',
        city: 'London',
        country: 'United Kingdom',
      );

      final ics = generateSingleEventIcal(
        event,
        dtStamp: DateTime.utc(2026, 12, 6, 15, 30, 45),
      )!;

      final unfolded = ics.replaceAll('\r\n ', '');
      expect(unfolded, contains('BEGIN:VCALENDAR\r\n'));
      expect(unfolded, contains('VERSION:2.0\r\n'));
      expect(unfolded, contains('PRODID:-//FrogletApps//RoboVolunteers//EN\r\n'));
      expect(unfolded, contains('DTSTAMP:20261206T153045Z\r\n'));
      expect(unfolded, contains('UID:re-v5rc-26-1001@robovolunteers.link\r\n'));
      expect(unfolded, contains('DTSTART;VALUE=DATE:20261231\r\n'));
      expect(unfolded, contains('DTEND;VALUE=DATE:20270101\r\n'));
      expect(unfolded, contains('END:VCALENDAR\r\n'));
    });

    test('multi-day event emits inclusive span + 1 day exclusive DTEND', () {
      const event = EventModel(
        sku: 'RE-V5RC-26-9102',
        name: 'UK VEX V5RC National Championship',
        program: 'V5RC',
        season: '2026-2027',
        startDate: '2026-12-18T09:00:00Z',
        endDate: '2026-12-20T17:00:00Z',
      );

      final ics = generateSingleEventIcal(event)!;
      final unfolded = ics.replaceAll('\r\n ', '');
      expect(unfolded, contains('DTSTART;VALUE=DATE:20261218\r\n'));
      expect(unfolded, contains('DTEND;VALUE=DATE:20261221\r\n'));
    });

    test('ISO timestamps with timezone offsets do not shift calendar date', () {
      const event = EventModel(
        sku: 'RE-VIQRC-26-2222',
        name: 'Late Offset Event',
        program: 'VIQRC',
        season: '2026-2027',
        startDate: '2026-12-19T23:30:00-08:00',
        endDate: '2026-12-19T23:59:00-08:00',
      );

      final ics = generateSingleEventIcal(event)!;
      final unfolded = ics.replaceAll('\r\n ', '');
      expect(unfolded, contains('DTSTART;VALUE=DATE:20261219\r\n'));
      expect(unfolded, contains('DTEND;VALUE=DATE:20261220\r\n'));
    });

    test('escapeIcalText escapes special characters and strips control chars',
        () {
      const raw = 'Line 1\\path, semi;colon\r\nLine 2\rLine 3\n\x00\x07\x7FEnd';
      expect(
        escapeIcalText(raw),
        equals(r'Line 1\\path\, semi\;colon\nLine 2\nLine 3\nEnd'),
      );
    });

    test(
        'foldIcalLine folds at <= 75 UTF-8 octets without splitting multi-byte chars and preserves CRLF',
        () {
      const longSummary =
          'SUMMARY:UK Robotics – Championship £100 Café Qualifier – Midlands & North West Region Extended Event Title 2026–2027';
      final folded = foldIcalLine(longSummary);
      final physicalLines = folded.split('\r\n');

      expect(physicalLines.length, greaterThan(1));
      for (var i = 0; i < physicalLines.length; i++) {
        final line = physicalLines[i];
        expect(utf8.encode(line).length, lessThanOrEqualTo(75));
        if (i > 0) {
          expect(line.startsWith(' '), isTrue);
        }
      }
      expect(folded.replaceAll('\r\n ', ''), equals(longSummary));

      const event = EventModel(
        sku: 'RE-V5RC-26-8888',
        name:
            'UK Robotics – Championship £100 Café Qualifier – Midlands & North West Region Extended Event Title',
        program: 'V5RC',
        season: '2026-2027',
        startDate: '2026-12-12',
        endDate: '2026-12-12',
        venue:
            'Very Long Exhibition Centre Hall A, Innovation Boulevard, Birmingham',
        city: 'Birmingham',
        region: 'West Midlands',
        country: 'United Kingdom',
      );
      final ics = generateSingleEventIcal(event)!;
      // Strict CRLF check: removing all \r\n leaves zero bare \r or \n
      final strippedCrlf = ics.replaceAll('\r\n', '');
      expect(strippedCrlf.contains('\n'), isFalse);
      expect(strippedCrlf.contains('\r'), isFalse);
      expect(ics.endsWith('\r\n'), isTrue);

      for (final line in ics.split('\r\n')) {
        expect(utf8.encode(line).length, lessThanOrEqualTo(75));
      }
    });

    test('multi-event export deduplicates by SKU and sorts chronologically', () {
      const decLater = EventModel(
        sku: 'RE-V5RC-26-0002',
        name: 'December Later Event',
        program: 'V5RC',
        season: '2026-2027',
        startDate: '2026-12-20',
        endDate: '2026-12-20',
      );
      const decEarlier = EventModel(
        sku: 'RE-VIQRC-26-0001',
        name: 'December Earlier Event',
        program: 'VIQRC',
        season: '2026-2027',
        startDate: '2026-12-10',
        endDate: '2026-12-10',
      );
      const duplicateLowerSku = EventModel(
        sku: 're-viqrc-26-0001',
        name: 'Duplicate Should Be Ignored',
        program: 'VIQRC',
        season: '2026-2027',
        startDate: '2026-12-10',
        endDate: '2026-12-10',
      );

      final ics = generateEventsIcal(
        events: [decLater, decEarlier, duplicateLowerSku],
        calendarName: 'My Events',
      )!;
      final unfolded = ics.replaceAll('\r\n ', '');

      expect('BEGIN:VEVENT'.allMatches(unfolded).length, equals(2));
      expect(unfolded.contains('Duplicate Should Be Ignored'), isFalse);
      expect(
        unfolded.indexOf('December Earlier Event'),
        lessThan(unfolded.indexOf('December Later Event')),
      );
    });

    test(
        'userSignup metadata is omitted when null and formatted with status/roles when provided',
        () {
      const event = EventModel(
        sku: 'RE-V5RC-26-9102',
        name: 'UK Nationals',
        program: 'V5RC',
        season: '2026-2027',
        startDate: '2026-12-18',
        endDate: '2026-12-20',
      );

      final publicIcs =
          generateSingleEventIcal(event)!.replaceAll('\r\n ', '');
      expect(publicIcs, isNot(contains('Your Status:')));
      expect(publicIcs, isNot(contains('Your Roles:')));
      expect(publicIcs, contains('STATUS:CONFIRMED\r\n'));

      final availableSignup = EventSignupModel(
        id: 'RE-V5RC-26-9102_vol-1',
        sku: 'RE-V5RC-26-9102',
        volunteerId: 'vol-1',
        volunteerName: 'Alex Turner',
        status: SignupStatus.available,
        offeredRoles: const ['ref', 'other'],
        otherRoleDescription: 'Field Setup Lead',
        updatedAt: DateTime(2026, 12, 1),
      );
      final availableIcs = generateSingleEventIcal(
        event,
        userSignup: availableSignup,
      )!
          .replaceAll('\r\n ', '');
      expect(availableIcs, contains('STATUS:TENTATIVE\r\n'));
      expect(availableIcs, contains('Your Status: Available'));
      expect(
        availableIcs,
        contains(r'Your Roles: Scorekeeper Referee\, Other (Field Setup Lead)'),
      );

      final verifiedConfirmedSignup = availableSignup.copyWith(
        status: SignupStatus.confirmed,
        epVerified: true,
        offeredRoles: const ['head_ref'],
        otherRoleDescription: '',
      );
      final confirmedIcs = generateSingleEventIcal(
        event,
        userSignup: verifiedConfirmedSignup,
      )!
          .replaceAll('\r\n ', '');
      expect(confirmedIcs, contains('STATUS:CONFIRMED\r\n'));
      expect(confirmedIcs, contains('Your Status: Confirmed (EP Verified)'));
      expect(confirmedIcs, contains('Your Roles: Head Referee'));
    });

    test('unparseable dates return null or are skipped in multi-event export',
        () {
      const invalidEvent = EventModel(
        sku: 'RE-V5RC-26-BAD1',
        name: 'Bad Date Event',
        program: 'V5RC',
        season: '2026-2027',
        startDate: 'invalid-date',
        endDate: 'invalid-date',
      );
      const validEvent = EventModel(
        sku: 'RE-V5RC-26-GOOD',
        name: 'Good Date Event',
        program: 'V5RC',
        season: '2026-2027',
        startDate: '2026-12-19',
        endDate: '2026-12-19',
      );

      expect(generateSingleEventIcal(invalidEvent), isNull);
      final mixed = generateEventsIcal(events: [invalidEvent, validEvent])!;
      final unfolded = mixed.replaceAll('\r\n ', '');
      expect('BEGIN:VEVENT'.allMatches(unfolded).length, equals(1));
      expect(unfolded, contains('Good Date Event'));
      expect(unfolded, isNot(contains('Bad Date Event')));
    });

    test('filename helpers sanitize SKUs, fallback slugs, and collection names',
        () {
      const skuEvent = EventModel(
        sku: ' re-v5rc-26-9102 / test ',
        name: 'Ignored Name',
        program: 'V5RC',
        season: '2026-2027',
        startDate: '2026-12-19',
        endDate: '2026-12-19',
      );
      expect(buildEventIcalFileName(skuEvent), equals('RE-V5RC-26-9102TEST.ics'));

      const noSkuEvent = EventModel(
        sku: '',
        name: 'London South: VEX IQ Qualifier!',
        program: 'VIQRC',
        season: '2026-2027',
        startDate: '2026-12-19',
        endDate: '2026-12-19',
      );
      expect(
        buildEventIcalFileName(noSkuEvent),
        equals('london-south-vex-iq-qualifier.ics'),
      );

      const emptyEvent = EventModel(
        sku: '   ',
        name: '   ',
        program: 'V5RC',
        season: '2026-2027',
        startDate: '2026-12-19',
        endDate: '2026-12-19',
      );
      expect(
        buildEventIcalFileName(emptyEvent),
        equals('robovolunteers-event.ics'),
      );

      expect(
        buildEventsIcalFileName('my-events'),
        equals('robovolunteers-my-events.ics'),
      );
      expect(
        buildEventsIcalFileName('Confirmed Events!'),
        equals('robovolunteers-confirmed-events.ics'),
      );
    });
  });

  group('iCalendar Export Widget Tests', () {
    const alexSession = AuthSession(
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

    MockClient buildMockEventsClient({bool failSkuLookup = false}) {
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
      ];

      return MockClient((request) async {
        final skuFilters = request.url.queryParametersAll['sku[]'] ?? const [];
        final programFilters =
            request.url.queryParametersAll['program[]'] ?? const [];

        if (failSkuLookup && skuFilters.isNotEmpty) {
          return http.Response('Offline', 503);
        }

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

    testWidgets(
        'EventCard exports individual event from Events List view and shows confirmation SnackBar',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1100, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final (exportService, saves) = createCapturedExportService();
      final authBackend = InMemoryAuthBackend(
        initialSession: alexSession,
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
              VexEventsService(client: buildMockEventsClient()),
            ),
            icalExportServiceProvider.overrideWithValue(exportService),
          ],
          child: const RoboVolunteersApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('event_card_export_ical_RE-V5RC-26-9102')),
      );
      await tester.pumpAndSettle();

      expect(saves.length, equals(1));
      expect(saves.first.fileName, equals('RE-V5RC-26-9102.ics'));
      final unfolded = saves.first.content.replaceAll('\r\n ', '');
      expect(unfolded, contains('BEGIN:VCALENDAR\r\n'));
      expect(unfolded, contains('DTSTART;VALUE=DATE:20261218\r\n'));
      expect(unfolded, contains('DTEND;VALUE=DATE:20261221\r\n'));
      expect(unfolded, contains('Your Status: Confirmed'));
      expect(unfolded, contains('Your Roles: Head Referee'));
      expect(find.text('Exported RE-V5RC-26-9102.ics'), findsOneWidget);
    });

    testWidgets(
        'EventCard exports individual event inside Calendar view selected-day section',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(430, 920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final (exportService, saves) = createCapturedExportService();
      final authBackend = InMemoryAuthBackend(
        initialSession: alexSession,
        initialProfile: alexVolunteer,
      );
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
            signupStoreProvider.overrideWithValue(InMemorySignupStore()),
            vexEventsServiceProvider.overrideWithValue(
              VexEventsService(client: buildMockEventsClient()),
            ),
            icalExportServiceProvider.overrideWithValue(exportService),
          ],
          child: const RoboVolunteersApp(initialRoute: '/calendar'),
        ),
      );
      await tester.pumpAndSettle();

      // Default selected day on 6 Dec 2026 is Sun 13 Dec (RE-VIQRC-26-8821)
      final exportFinder =
          find.byKey(const Key('event_card_export_ical_RE-VIQRC-26-8821'));
      await tester.ensureVisible(exportFinder);
      await tester.pumpAndSettle();
      await tester.tap(exportFinder);
      await tester.pumpAndSettle();

      expect(saves.length, equals(1));
      expect(saves.first.fileName, equals('RE-VIQRC-26-8821.ics'));
      final unfolded = saves.first.content.replaceAll('\r\n ', '');
      expect(unfolded, contains('London South VEX IQ Robotics Challenge'));
      expect(unfolded, isNot(contains('Your Status:')));
      expect(find.text('Exported RE-VIQRC-26-8821.ics'), findsOneWidget);
    });

    testWidgets(
        'EventRosterScreen exports single event with signup metadata on wide and narrow viewports',
        (WidgetTester tester) async {
      const event = EventModel(
        id: 54101,
        sku: 'RE-V5RC-26-9102',
        name: 'UK VEX V5RC National Championship 2026-2027',
        program: 'V5RC',
        season: '2026-2027',
        startDate: '2026-12-18T09:00:00Z',
        endDate: '2026-12-20T17:00:00Z',
        venue: 'Telford International Centre',
        city: 'Telford',
        region: 'Midlands',
        country: 'United Kingdom',
      );

      for (final includeSignup in [true, false]) {
        tester.view.physicalSize =
            includeSignup ? const Size(1000, 1200) : const Size(430, 920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final (exportService, saves) = createCapturedExportService();
        final authBackend = InMemoryAuthBackend(
          initialSession: alexSession,
          initialProfile: alexVolunteer,
        );
        addTearDown(authBackend.dispose);

        final signupStore = InMemorySignupStore(
          initialSignups: includeSignup
              ? [
                  EventSignupModel(
                    id: 'RE-V5RC-26-9102_vol-alex-turner',
                    sku: 'RE-V5RC-26-9102',
                    volunteerId: alexVolunteer.id,
                    volunteerName: alexVolunteer.name,
                    status: SignupStatus.available,
                    offeredRoles: const ['ref'],
                    updatedAt: DateTime(2026, 12, 1),
                  ),
                ]
              : const [],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authBackendProvider.overrideWithValue(authBackend),
              otpAuthApiClientProvider.overrideWithValue(
                OtpAuthApiClient(
                  httpClient: MockClient((_) async => http.Response('', 404)),
                ),
              ),
              signupStoreProvider.overrideWithValue(signupStore),
              icalExportServiceProvider.overrideWithValue(exportService),
            ],
            child: const MaterialApp(
              home: EventRosterScreen(event: event),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('roster_export_ical_button')), findsOneWidget);
        expect(find.text('VEX Events Page'), findsOneWidget);

        await tester.tap(find.byKey(const Key('roster_export_ical_button')));
        await tester.pumpAndSettle();

        expect(saves.length, equals(1));
        expect(saves.first.fileName, equals('RE-V5RC-26-9102.ics'));
        final unfolded = saves.first.content.replaceAll('\r\n ', '');
        if (includeSignup) {
          expect(unfolded, contains('STATUS:TENTATIVE\r\n'));
          expect(unfolded, contains('Your Status: Available'));
          expect(unfolded, contains('Your Roles: Scorekeeper Referee'));
        } else {
          expect(unfolded, contains('STATUS:CONFIRMED\r\n'));
          expect(unfolded, isNot(contains('Your Status:')));
        }
      }
    });

    testWidgets(
        'EventsListScreen Export menu exports My Events (across hidden filters), My Confirmed Events, and Filtered/Shown Events',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1100, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final (exportService, saves) = createCapturedExportService();
      final authBackend = InMemoryAuthBackend(
        initialSession: alexSession,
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
          EventSignupModel(
            id: 'RE-VIQRC-26-8821_vol-alex-turner',
            sku: 'RE-VIQRC-26-8821',
            volunteerId: alexVolunteer.id,
            volunteerName: alexVolunteer.name,
            status: SignupStatus.available,
            offeredRoles: const ['ref'],
            updatedAt: DateTime(2026, 12, 1),
          ),
        ],
      );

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
              VexEventsService(client: buildMockEventsClient()),
            ),
            icalExportServiceProvider.overrideWithValue(exportService),
          ],
          child: const RoboVolunteersApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Filter UI to VEX V5 only (hiding RE-VIQRC-26-8821 from shownEvents)
      await tester.tap(find.widgetWithText(FilterChip, 'VEX V5'));
      await tester.pumpAndSettle();

      // 1. Export "My Events" -> still fetches and exports both V5RC + VIQRC signups
      await tester.tap(find.byKey(const Key('events_export_ical_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_ical_my_events')));
      await tester.pumpAndSettle();

      expect(saves.length, equals(1));
      expect(saves.last.fileName, equals('robovolunteers-my-events.ics'));
      final myEventsIcs = saves.last.content.replaceAll('\r\n ', '');
      expect('BEGIN:VEVENT'.allMatches(myEventsIcs).length, equals(2));
      expect(myEventsIcs, contains('RE-V5RC-26-9102'));
      expect(myEventsIcs, contains('RE-VIQRC-26-8821'));
      expect(myEventsIcs, contains('STATUS:CONFIRMED\r\n'));
      expect(myEventsIcs, contains('STATUS:TENTATIVE\r\n'));
      expect(
        find.text('Exported 2 events to robovolunteers-my-events.ics'),
        findsOneWidget,
      );

      // 2. Export "My Confirmed Events" -> exports only Confirmed signup
      await tester.tap(find.byKey(const Key('events_export_ical_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_ical_my_confirmed')));
      await tester.pumpAndSettle();

      expect(saves.length, equals(2));
      expect(saves.last.fileName, equals('robovolunteers-confirmed-events.ics'));
      final confirmedIcs = saves.last.content.replaceAll('\r\n ', '');
      expect('BEGIN:VEVENT'.allMatches(confirmedIcs).length, equals(1));
      expect(confirmedIcs, contains('RE-V5RC-26-9102'));
      expect(confirmedIcs, isNot(contains('RE-VIQRC-26-8821')));

      // 3. Export "Filtered Events (2)" -> exports only currently shown VEX V5 events
      await tester.tap(find.byKey(const Key('events_export_ical_button')));
      await tester.pumpAndSettle();
      expect(find.text('Filtered Events (2)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('export_ical_shown_events')));
      await tester.pumpAndSettle();

      expect(saves.length, equals(3));
      expect(saves.last.fileName, equals('robovolunteers-events.ics'));
      final shownIcs = saves.last.content.replaceAll('\r\n ', '');
      expect('BEGIN:VEVENT'.allMatches(shownIcs).length, equals(2));
      expect(shownIcs, contains('RE-V5RC-26-9102'));
      expect(shownIcs, contains('RE-V5RC-26-7734'));
      expect(shownIcs, isNot(contains('RE-VIQRC-26-8821')));
    });

    testWidgets(
        'EventsListScreen Export menu handles empty signups and offline SKU fetch errors gracefully',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final (exportService, saves) = createCapturedExportService();
      final authBackend = InMemoryAuthBackend(
        initialSession: alexSession,
        initialProfile: alexVolunteer,
      );
      addTearDown(authBackend.dispose);

      // Case A: zero signups -> friendly message, no save invoked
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
              VexEventsService(client: buildMockEventsClient()),
            ),
            icalExportServiceProvider.overrideWithValue(exportService),
          ],
          child: const RoboVolunteersApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const Key('events_export_ical_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_ical_my_events')));
      await tester.pumpAndSettle();

      expect(saves, isEmpty);
      expect(
        find.text('You are not signed up for any events yet.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('events_export_ical_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_ical_my_confirmed')));
      await tester.pumpAndSettle();

      expect(saves, isEmpty);
      expect(
        find.text('You have no confirmed events to export.'),
        findsOneWidget,
      );

      // Case B: signup exists for an event missing from shownEvents, and SKU fetch fails
      final offlineSignupStore = InMemorySignupStore(
        initialSignups: [
          EventSignupModel(
            id: 'RE-VEXU-27-5512_vol-alex-turner',
            sku: 'RE-VEXU-27-5512',
            volunteerId: alexVolunteer.id,
            volunteerName: alexVolunteer.name,
            status: SignupStatus.confirmed,
            offeredRoles: const ['ref'],
            updatedAt: DateTime(2026, 12, 1),
          ),
        ],
      );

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
            signupStoreProvider.overrideWithValue(offlineSignupStore),
            vexEventsServiceProvider.overrideWithValue(
              VexEventsService(
                client: buildMockEventsClient(failSkuLookup: true),
              ),
            ),
            icalExportServiceProvider.overrideWithValue(exportService),
          ],
          child: const RoboVolunteersApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('events_export_ical_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_ical_my_events')));
      await tester.pumpAndSettle();

      expect(saves, isEmpty);
      expect(
        find.text('Unable to load your events for export. Please try again.'),
        findsOneWidget,
      );
    });
  });
}
