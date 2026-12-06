import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:robovolunteers/main.dart';
import 'package:robovolunteers/features/auth_invites/services/auth_service.dart';
import 'package:robovolunteers/features/auth_invites/services/otp_auth_api_client.dart';
import 'package:robovolunteers/features/auth_invites/state/auth_provider.dart';
import 'package:robovolunteers/features/events/services/vex_events_service.dart';
import 'package:robovolunteers/features/events/state/events_provider.dart';
import 'package:robovolunteers/features/events/widgets/event_date_range_picker_dialog.dart';
import 'package:robovolunteers/features/profile/models/volunteer_model.dart';
import 'package:robovolunteers/features/volunteering/models/signup_model.dart';
import 'package:robovolunteers/features/volunteering/services/volunteer_repository.dart';
import 'package:robovolunteers/features/volunteering/state/volunteering_provider.dart';

void main() {
  late MockClient offlineClient;

  MockClient buildMockEventsClient() {
    final now = DateTime.now();
    final fixtures = [
      {
        'id': 54101,
        'sku': 'RE-V5RC-26-9102',
        'name': 'UK VEX V5RC National Championship 2026-2027',
        'program': {'id': 1, 'code': 'V5RC'},
        'season': {'id': 204, 'name': '2026-2027'},
        'start': now.add(const Duration(days: 14)).toIso8601String(),
        'end': now.add(const Duration(days: 16)).toIso8601String(),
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
        'start': now.add(const Duration(days: 7)).toIso8601String(),
        'end': now.add(const Duration(days: 7)).toIso8601String(),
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
        'name': 'Midlands Autumn V5RC Regional Qualifier',
        'program': {'id': 1, 'code': 'V5RC'},
        'season': {'id': 204, 'name': '2026-2027'},
        'start': now.add(const Duration(days: 21)).toIso8601String(),
        'end': now.add(const Duration(days: 21)).toIso8601String(),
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
        'start': now.add(const Duration(days: 28)).toIso8601String(),
        'end': now.add(const Duration(days: 28)).toIso8601String(),
        'location': {
          'venue': 'Manchester Central Convention Complex',
          'city': 'Manchester',
          'region': 'North West',
          'country': 'United Kingdom',
        },
      },
      {
        'id': 54105,
        'sku': 'RE-VEXU-26-5512',
        'name': 'UK & Ireland VEX U University Invitational',
        'program': {'id': 4, 'code': 'VEX U'},
        'season': {'id': 205, 'name': '2026-2027'},
        'start': now.add(const Duration(days: 35)).toIso8601String(),
        'end': now.add(const Duration(days: 36)).toIso8601String(),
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
          final progId = prog['id'].toString();
          if (!programFilters.contains(progId)) {
            return false;
          }
        }
        return true;
      }).toList();

      return http.Response(jsonEncode({'data': matched}), 200);
    });
  }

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

  setUp(() {
    offlineClient = MockClient((_) async => http.Response('Offline', 503));
  });

  test('Filter option constants organize event types and signup statuses cleanly',
      () {
    expect(
      kEventTypeFilterOptions,
      equals(['All', 'VEX V5', 'VEX IQ', 'VEX U']),
    );
    expect(
      kSignupStatusFilterOptions,
      equals(['My Events', 'Confirmed', 'Available']),
    );
  });

  test('VexEventsService filters VEX V5, VEX IQ, and combined SKU+program+query',
      () async {
    final service = VexEventsService(client: buildMockEventsClient());

    final v5Events = await service.searchUkEvents(program: 'VEX V5');
    expect(v5Events, isNotEmpty);
    expect(v5Events.every((e) => e.program == 'V5RC'), isTrue);

    final iqEvents = await service.searchUkEvents(program: 'VEX IQ');
    expect(iqEvents, isNotEmpty);
    expect(iqEvents.every((e) => e.program == 'VIQRC'), isTrue);

    final myEvents = await service.searchEventsBySkus(
      skus: {'RE-V5RC-26-9102', 'RE-VIQRC-26-8821'},
    );
    expect(
      myEvents.map((e) => e.sku).toSet(),
      equals({'RE-V5RC-26-9102', 'RE-VIQRC-26-8821'}),
    );

    final combinedProgramEvents = await service.searchEventsBySkus(
      skus: {'RE-V5RC-26-9102', 'RE-VIQRC-26-8821'},
      program: 'VEX IQ',
    );
    expect(
      combinedProgramEvents.map((e) => e.sku).toList(),
      equals(['RE-VIQRC-26-8821']),
    );
  });

  test('VexEventsService passes program IDs for VEX V5 and VEX IQ to API',
      () async {
    final requestedUris = <Uri>[];
    final mockApiClient = MockClient((request) async {
      requestedUris.add(request.url);
      return http.Response(
        jsonEncode({
          'data': [
            {
              'id': 1,
              'sku': 'RE-V5RC-26-1111',
              'name': 'Test V5 Event',
              'program': {'code': 'V5RC'},
              'season': {'name': '2026-2027'},
              'start': '2026-11-01T09:00:00Z',
              'end': '2026-11-01T17:00:00Z',
            }
          ],
        }),
        200,
      );
    });

    final service = VexEventsService(client: mockApiClient);
    await service.searchUkEvents(program: 'VEX V5');
    expect(requestedUris.last.queryParametersAll['program[]'], equals(['1']));
    expect(requestedUris.last.queryParametersAll['season[]'], equals(['204']));

    await service.searchUkEvents(program: 'VEX IQ');
    expect(requestedUris.last.queryParametersAll['program[]'], equals(['41']));
    expect(requestedUris.last.queryParametersAll['season[]'], equals(['203']));
  });

  test(
      'VexEventsService uses robovolunteers.link and test.robovolunteers.link proxies before events.vex.com fallback',
      () async {
    final requestedUris = <Uri>[];
    final mockFallbackClient = MockClient((request) async {
      requestedUris.add(request.url);
      return http.Response('Service Unavailable', 503);
    });

    final service = VexEventsService(client: mockFallbackClient);

    await expectLater(
      () => service.searchUkEvents(program: 'VEX V5'),
      throwsA(isA<VexEventsException>()),
    );
    expect(
      requestedUris.map((u) => '${u.scheme}://${u.host}${u.path}').toList(),
      equals([
        'https://robovolunteers.link/api/vexevents/events',
        'https://test.robovolunteers.link/api/vexevents/events',
        'https://events.vex.com/api/v2/events',
      ]),
    );

    requestedUris.clear();

    await expectLater(
      () => service.searchEventsBySkus(skus: {'RE-V5RC-26-9102'}),
      throwsA(isA<VexEventsException>()),
    );
    expect(
      requestedUris.map((u) => '${u.scheme}://${u.host}${u.path}').toList(),
      equals([
        'https://robovolunteers.link/api/vexevents/events',
        'https://test.robovolunteers.link/api/vexevents/events',
        'https://events.vex.com/api/v2/events',
      ]),
    );
  });

  testWidgets(
      'Wide screen shows single-row filters with vertical divider, combined filters, and far-right Clear button',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1100, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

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
          updatedAt: DateTime(2026, 11, 1),
        ),
        EventSignupModel(
          id: 'RE-VIQRC-26-8821_vol-alex-turner',
          sku: 'RE-VIQRC-26-8821',
          volunteerId: alexVolunteer.id,
          volunteerName: alexVolunteer.name,
          status: SignupStatus.available,
          offeredRoles: const ['ref'],
          updatedAt: DateTime(2026, 11, 1),
        ),
        EventSignupModel(
          id: 'RE-V5RC-26-7734_vol-alex-turner',
          sku: 'RE-V5RC-26-7734',
          volunteerId: alexVolunteer.id,
          volunteerName: alexVolunteer.name,
          status: SignupStatus.available,
          offeredRoles: const ['ref'],
          updatedAt: DateTime(2026, 11, 1),
        ),
      ],
    );

    final container = ProviderContainer(
      overrides: [
        authBackendProvider.overrideWithValue(authBackend),
        otpAuthApiClientProvider.overrideWithValue(
          OtpAuthApiClient(httpClient: offlineClient),
        ),
        signupStoreProvider.overrideWithValue(signupStore),
        vexEventsServiceProvider
            .overrideWithValue(VexEventsService(client: buildMockEventsClient())),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RoboVolunteersApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('filters_single_line_layout')), findsOneWidget);
    expect(
      find.byKey(const Key('event_filters_vertical_divider')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('event_filters_vertical_divider_2')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('clear_filters_button')), findsOneWidget);

    final group1Rect =
        tester.getRect(find.byKey(const Key('filter_group_event_types')));
    final dividerRect =
        tester.getRect(find.byKey(const Key('event_filters_vertical_divider')));
    final group2Rect =
        tester.getRect(find.byKey(const Key('filter_group_signup_status')));
    final divider2Rect = tester.getRect(
      find.byKey(const Key('event_filters_vertical_divider_2')),
    );
    final dateGroupRect =
        tester.getRect(find.byKey(const Key('filter_group_date_range')));
    final group3Rect =
        tester.getRect(find.byKey(const Key('filter_group_clear')));

    expect(dividerRect.left, greaterThanOrEqualTo(group1Rect.right));
    expect(group2Rect.left, greaterThanOrEqualTo(dividerRect.right));
    expect(divider2Rect.left, greaterThanOrEqualTo(group2Rect.right));
    expect(dateGroupRect.left, greaterThanOrEqualTo(divider2Rect.right));
    expect(group3Rect.left, greaterThan(group2Rect.right));

    expect((group1Rect.center.dy - group2Rect.center.dy).abs(), lessThan(4));
    expect(
      (group2Rect.center.dy - dateGroupRect.center.dy).abs(),
      lessThan(4),
    );
    expect((group2Rect.center.dy - group3Rect.center.dy).abs(), lessThan(4));

    // 1. Filter by Confirmed -> only RE-V5RC-26-9102
    await tester.tap(find.widgetWithText(FilterChip, 'Confirmed'));
    await tester.pumpAndSettle();
    expect(
      find.text('UK VEX V5RC National Championship 2026-2027'),
      findsOneWidget,
    );
    expect(find.text('Midlands Autumn V5RC Regional Qualifier'), findsNothing);
    expect(find.text('London South VEX IQ Robotics Challenge'), findsNothing);

    // 2. Filter by Available -> shows both Available signups (V5 + IQ)
    await tester.tap(find.widgetWithText(FilterChip, 'Available'));
    await tester.pumpAndSettle();
    expect(
      find.text('UK VEX V5RC National Championship 2026-2027'),
      findsNothing,
    );
    expect(
      find.text('Midlands Autumn V5RC Regional Qualifier'),
      findsOneWidget,
    );
    expect(find.text('London South VEX IQ Robotics Challenge'), findsOneWidget);

    // 3. Combine VEX V5 + Available -> narrows to only Midlands Autumn V5RC Regional Qualifier
    await tester.tap(find.widgetWithText(FilterChip, 'VEX V5'));
    await tester.pumpAndSettle();
    expect(
      find.text('Midlands Autumn V5RC Regional Qualifier'),
      findsOneWidget,
    );
    expect(find.text('London South VEX IQ Robotics Challenge'), findsNothing);

    // 4. Tap Clear -> resets all filters back to showing all 5 UK events
    await tester.tap(find.byKey(const Key('clear_filters_button')));
    await tester.pumpAndSettle();
    expect(container.read(selectedProgramFilterProvider), equals('All'));
    expect(container.read(selectedSignupFilterProvider), isNull);
    expect(
      find.text('UK VEX V5RC National Championship 2026-2027'),
      findsOneWidget,
    );
    expect(find.text('London South VEX IQ Robotics Challenge'), findsOneWidget);
    expect(
      find.text('Midlands Autumn V5RC Regional Qualifier'),
      findsOneWidget,
    );
  });

  testWidgets(
      'Narrow screen centre-aligns the three filter groups with horizontal lines between them',
      (WidgetTester tester) async {
    const screenWidth = 500.0;
    tester.view.physicalSize = const Size(screenWidth, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final authBackend = InMemoryAuthBackend(
      initialSession: alexSession,
      initialProfile: alexVolunteer,
    );
    addTearDown(authBackend.dispose);

    final container = ProviderContainer(
      overrides: [
        authBackendProvider.overrideWithValue(authBackend),
        otpAuthApiClientProvider.overrideWithValue(
          OtpAuthApiClient(httpClient: offlineClient),
        ),
        signupStoreProvider.overrideWithValue(InMemorySignupStore()),
        vexEventsServiceProvider
            .overrideWithValue(VexEventsService(client: buildMockEventsClient())),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RoboVolunteersApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('filters_three_line_layout')), findsOneWidget);
    expect(
      find.byKey(const Key('event_filters_vertical_divider')),
      findsNothing,
    );
    expect(
      find.byKey(const Key('event_filters_horizontal_divider_1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('event_filters_horizontal_divider_2')),
      findsOneWidget,
    );

    final group1Row = find.descendant(
      of: find.byKey(const Key('filter_group_event_types')),
      matching: find.byType(Row),
    );
    final group2Row = find.descendant(
      of: find.byKey(const Key('filter_group_signup_status')),
      matching: find.byType(Row),
    );
    final clearButton = find.byKey(const Key('clear_filters_button'));
    final divider1 =
        find.byKey(const Key('event_filters_horizontal_divider_1'));
    final divider2 =
        find.byKey(const Key('event_filters_horizontal_divider_2'));

    final group1Center = tester.getCenter(group1Row);
    final divider1Center = tester.getCenter(divider1);
    final group2Center = tester.getCenter(group2Row);
    final divider2Center = tester.getCenter(divider2);
    final clearCenter = tester.getCenter(clearButton);

    expect(group1Center.dy, lessThan(divider1Center.dy));
    expect(divider1Center.dy, lessThan(group2Center.dy));
    expect(group2Center.dy, lessThan(divider2Center.dy));
    expect(divider2Center.dy, lessThan(clearCenter.dy));

    const midpoint = screenWidth / 2;
    expect((group1Center.dx - midpoint).abs(), lessThan(2.0));
    expect((divider1Center.dx - midpoint).abs(), lessThan(2.0));
    expect((group2Center.dx - midpoint).abs(), lessThan(2.0));
    expect((divider2Center.dx - midpoint).abs(), lessThan(2.0));
    expect((clearCenter.dx - midpoint).abs(), lessThan(2.0));
  });

  testWidgets('Signup filters show helpful empty state when user has no signups',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1100, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const newSession = AuthSession(
      uid: 'vol-new-user',
      email: 'new@example.org',
    );
    const newUser = VolunteerModel(
      id: 'vol-new-user',
      name: 'New Volunteer',
      email: 'new@example.org',
      qualifications: ['ref'],
      forwardingAddress: 'vol-new00000@volunteer.roboref.app',
    );

    final authBackend = InMemoryAuthBackend(
      initialSession: newSession,
      initialProfile: newUser,
    );
    addTearDown(authBackend.dispose);

    final container = ProviderContainer(
      overrides: [
        authBackendProvider.overrideWithValue(authBackend),
        otpAuthApiClientProvider.overrideWithValue(
          OtpAuthApiClient(httpClient: offlineClient),
        ),
        signupStoreProvider.overrideWithValue(InMemorySignupStore()),
        vexEventsServiceProvider
            .overrideWithValue(VexEventsService(client: buildMockEventsClient())),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RoboVolunteersApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilterChip, 'My Events'));
    await tester.pumpAndSettle();
    expect(
      find.text('You are not signed up for any events yet.'),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(FilterChip, 'Confirmed'));
    await tester.pumpAndSettle();
    expect(
      find.text('You have no confirmed events yet.'),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(FilterChip, 'Available'));
    await tester.pumpAndSettle();
    expect(
      find.text('You have no events marked as Available.'),
      findsOneWidget,
    );
  });

  testWidgets(
      'VexEventsService throws and EventsListScreen shows error message with Retry when API cannot be reached',
      (WidgetTester tester) async {
    final failingService = VexEventsService(client: offlineClient);

    await expectLater(
      () => failingService.searchUkEvents(),
      throwsA(isA<VexEventsException>()),
    );
    await expectLater(
      () => failingService.searchEventsBySkus(skus: {'RE-V5RC-26-9102'}),
      throwsA(isA<VexEventsException>()),
    );

    final authBackend = InMemoryAuthBackend(
      initialSession: alexSession,
      initialProfile: alexVolunteer,
    );
    addTearDown(authBackend.dispose);

    final container = ProviderContainer(
      overrides: [
        authBackendProvider.overrideWithValue(authBackend),
        otpAuthApiClientProvider.overrideWithValue(
          OtpAuthApiClient(httpClient: offlineClient),
        ),
        signupStoreProvider.overrideWithValue(InMemorySignupStore()),
        vexEventsServiceProvider.overrideWithValue(failingService),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RoboVolunteersApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Error loading events: Unable to load event data from VEX Events. Please check your connection and try again.',
      ),
      findsOneWidget,
    );
    expect(find.widgetWithText(ElevatedButton, 'Retry'), findsOneWidget);
    expect(
      find.text('UK VEX V5RC National Championship 2026-2027'),
      findsNothing,
    );
  });

  group('Date Filter Unit & Widget Tests', () {
    final fixedToday = DateTime(2026, 12, 6, 12, 0);

    MockClient buildDatedEventsClient({List<Uri>? requestedUris}) {
      final fixtures = [
        {
          'id': 60001,
          'sku': 'RE-V5RC-25-1001',
          'name': 'Historic 2025 Autumn Scrimmage',
          'program': {'id': 1, 'code': 'V5RC'},
          'season': {'id': 197, 'name': '2025-2026'},
          'start': '2025-11-10T09:00:00Z',
          'end': '2025-11-10T17:00:00Z',
          'location': {
            'venue': 'Old Hall',
            'city': 'Leeds',
            'region': 'Yorkshire',
            'country': 'United Kingdom',
          },
        },
        {
          'id': 60002,
          'sku': 'RE-VIQRC-26-2001',
          'name': 'Past November 2026 IQ Qualifier',
          'program': {'id': 41, 'code': 'VIQRC'},
          'season': {'id': 203, 'name': '2026-2027'},
          'start': '2026-11-20T09:00:00Z',
          'end': '2026-11-20T17:00:00Z',
          'location': {
            'venue': 'Bristol Arena',
            'city': 'Bristol',
            'region': 'South West',
            'country': 'United Kingdom',
          },
        },
        {
          'id': 60003,
          'sku': 'RE-V5RC-26-3001',
          'name': 'Ongoing Weekend Regional',
          'program': {'id': 1, 'code': 'V5RC'},
          'season': {'id': 204, 'name': '2026-2027'},
          'start': '2026-12-05T09:00:00Z',
          'end': '2026-12-06T17:00:00Z',
          'location': {
            'venue': 'NEC Birmingham',
            'city': 'Birmingham',
            'region': 'Midlands',
            'country': 'United Kingdom',
          },
        },
        {
          'id': 60004,
          'sku': 'RE-V5RC-26-4001',
          'name': 'December Today Tournament',
          'program': {'id': 1, 'code': 'V5RC'},
          'season': {'id': 204, 'name': '2026-2027'},
          'start': '2026-12-06T09:00:00Z',
          'end': '2026-12-06T17:00:00Z',
          'location': {
            'venue': 'London ExCeL',
            'city': 'London',
            'region': 'Greater London',
            'country': 'United Kingdom',
          },
        },
        {
          'id': 60005,
          'sku': 'RE-VIQRC-26-5001',
          'name': 'Mid-December IQ Challenge',
          'program': {'id': 41, 'code': 'VIQRC'},
          'season': {'id': 203, 'name': '2026-2027'},
          'start': '2026-12-20T09:00:00Z',
          'end': '2026-12-20T17:00:00Z',
          'location': {
            'venue': 'Manchester Central',
            'city': 'Manchester',
            'region': 'North West',
            'country': 'United Kingdom',
          },
        },
        {
          'id': 60006,
          'sku': 'RE-VEXU-27-6001',
          'name': 'February 2027 VEX U Open',
          'program': {'id': 4, 'code': 'VEX U'},
          'season': {'id': 205, 'name': '2026-2027'},
          'start': '2027-02-14T09:00:00Z',
          'end': '2027-02-15T17:00:00Z',
          'location': {
            'venue': 'Oxford Union',
            'city': 'Oxford',
            'region': 'South East',
            'country': 'United Kingdom',
          },
        },
      ];

      return MockClient((request) async {
        requestedUris?.add(request.url);
        final skuFilters = request.url.queryParametersAll['sku[]'] ?? const [];
        final programFilters =
            request.url.queryParametersAll['program[]'] ?? const [];
        final seasonFilters =
            request.url.queryParametersAll['season[]'] ?? const [];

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
          if (seasonFilters.isNotEmpty) {
            final season = item['season'] as Map<String, dynamic>;
            if (!seasonFilters.contains(season['id'].toString())) {
              return false;
            }
          }
          return true;
        }).toList();

        return http.Response(jsonEncode({'data': matched}), 200);
      });
    }

    test('EventDateFilter default and formatDateFilterChipLabel formatting',
        () {
      final defaultFilter = EventDateFilter.defaultForToday(fixedToday);
      expect(defaultFilter.startDate, equals(DateTime.utc(2026, 12, 6)));
      expect(defaultFilter.endDate, isNull);
      expect(defaultFilter.isDefaultFor(fixedToday), isTrue);

      expect(
        formatDateFilterChipLabel(defaultFilter, fixedToday),
        equals('From 6 Dec 2026'),
      );
      expect(
        formatDateFilterChipLabel(
          const EventDateFilter(startDate: null, endDate: null),
          fixedToday,
        ),
        equals('All dates'),
      );
      expect(
        formatDateFilterChipLabel(
          EventDateFilter(
            startDate: DateTime.utc(2026, 12, 6),
            endDate: DateTime.utc(2026, 12, 6),
          ),
          fixedToday,
        ),
        equals('6 Dec 2026'),
      );
      expect(
        formatDateFilterChipLabel(
          EventDateFilter(
            startDate: DateTime.utc(2026, 11, 1),
            endDate: DateTime.utc(2026, 12, 31),
          ),
          fixedToday,
        ),
        equals('1 Nov – 31 Dec 2026'),
      );
      expect(
        formatDateFilterChipLabel(
          EventDateFilter(
            startDate: DateTime.utc(2026, 12, 6),
            endDate: DateTime.utc(2027, 1, 15),
          ),
          fixedToday,
        ),
        equals('6 Dec 2026 – 15 Jan 2027'),
      );
      expect(
        formatDateFilterChipLabel(
          EventDateFilter(
            startDate: null,
            endDate: DateTime.utc(2026, 12, 5),
          ),
          fixedToday,
        ),
        equals('Until 5 Dec 2026'),
      );
    });

    test(
        'VexEventsService date filtering handles ongoing events, bounds, and out-of-season API queries',
        () async {
      final requestedUris = <Uri>[];
      final service = VexEventsService(
        client: buildDatedEventsClient(requestedUris: requestedUris),
      );

      // Current-season startDate=2026-12-06: keeps season[], excludes Nov 2026, includes ongoing Dec 5-6
      final upcoming = await service.searchUkEvents(
        startDate: DateTime.utc(2026, 12, 6),
      );
      expect(
        requestedUris.last.queryParametersAll['season[]'],
        equals(['204', '203', '205', '206']),
      );
      expect(
        requestedUris.last.queryParameters.containsKey('start'),
        isFalse,
      );
      expect(
        upcoming.map((e) => e.sku).toSet(),
        equals({
          'RE-V5RC-26-3001',
          'RE-V5RC-26-4001',
          'RE-VIQRC-26-5001',
          'RE-VEXU-27-6001',
        }),
      );

      // Bounded endDate=2026-12-20 excludes February 2027 event
      final bounded = await service.searchUkEvents(
        startDate: DateTime.utc(2026, 12, 6),
        endDate: DateTime.utc(2026, 12, 20),
      );
      expect(
        bounded.map((e) => e.sku).toSet(),
        equals({
          'RE-V5RC-26-3001',
          'RE-V5RC-26-4001',
          'RE-VIQRC-26-5001',
        }),
      );

      // Out-of-season startDate=2025-11-01: omits season[], passes RFC 3339 start/end, returns 2025 event
      final older = await service.searchUkEvents(
        startDate: DateTime.utc(2025, 11, 1),
        endDate: DateTime.utc(2025, 11, 30),
      );
      expect(
        requestedUris.last.queryParametersAll['season[]'],
        isNull,
      );
      expect(
        VexEventsService.formatApiStartTimestamp(DateTime.utc(2026, 12, 6)),
        equals('2026-12-05T23:59:59Z'),
      );
      expect(
        VexEventsService.formatApiStartTimestamp(DateTime.utc(2027, 1, 1)),
        equals('2026-12-31T23:59:59Z'),
      );
      expect(
        requestedUris.last.queryParameters['start'],
        equals('2025-10-31T23:59:59Z'),
      );
      expect(
        requestedUris.last.queryParameters['end'],
        equals('2025-11-30T23:59:59Z'),
      );
      expect(older.map((e) => e.sku).toList(), equals(['RE-V5RC-25-1001']));

      // searchEventsBySkus also respects date range
      final bySkuFiltered = await service.searchEventsBySkus(
        skus: {'RE-VIQRC-26-2001', 'RE-V5RC-26-4001'},
        startDate: DateTime.utc(2026, 12, 6),
      );
      expect(
        bySkuFiltered.map((e) => e.sku).toList(),
        equals(['RE-V5RC-26-4001']),
      );
    });

    testWidgets(
        'EventsListScreen defaults to today onward with no end date and lets users pick older or bounded date ranges',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final authBackend = InMemoryAuthBackend(
        initialSession: alexSession,
        initialProfile: alexVolunteer,
      );
      addTearDown(authBackend.dispose);

      final container = ProviderContainer(
        overrides: [
          calendarClockProvider.overrideWithValue(() => fixedToday),
          authBackendProvider.overrideWithValue(authBackend),
          otpAuthApiClientProvider.overrideWithValue(
            OtpAuthApiClient(httpClient: offlineClient),
          ),
          signupStoreProvider.overrideWithValue(InMemorySignupStore()),
          vexEventsServiceProvider
              .overrideWithValue(VexEventsService(client: buildDatedEventsClient())),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const RoboVolunteersApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Default state: startDate == 2026-12-06, endDate == null
      final initialFilter = container.read(eventDateFilterProvider);
      expect(initialFilter.startDate, equals(DateTime.utc(2026, 12, 6)));
      expect(initialFilter.endDate, isNull);
      expect(find.text('From 6 Dec 2026'), findsOneWidget);

      // Past events are hidden; ongoing multi-day, today, and future events are shown
      expect(find.text('Historic 2025 Autumn Scrimmage'), findsNothing);
      expect(find.text('Past November 2026 IQ Qualifier'), findsNothing);
      expect(find.text('Ongoing Weekend Regional'), findsOneWidget);
      expect(find.text('December Today Tournament'), findsOneWidget);
      expect(find.text('Mid-December IQ Challenge'), findsOneWidget);
      expect(find.text('February 2027 VEX U Open'), findsOneWidget);

      // Open dialog: verifies start is Sun, 6 Dec 2026 and end is No end date
      await tester.tap(find.byKey(const Key('event_date_filter_button')));
      await tester.pumpAndSettle();
      expect(find.text('Filter by Date'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('date_filter_start_field')),
          matching: find.text('Sun, 6 Dec 2026'),
        ),
        findsOneWidget,
      );
      expect(find.text('No end date'), findsOneWidget);

      // Pick "All dates" preset and Apply -> older events become visible
      await tester.tap(find.byKey(const Key('date_preset_all_dates')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('date_filter_apply_button')));
      await tester.pumpAndSettle();

      expect(find.text('All dates'), findsOneWidget);
      expect(find.text('Historic 2025 Autumn Scrimmage'), findsOneWidget);
      expect(find.text('Past November 2026 IQ Qualifier'), findsOneWidget);
      expect(find.text('February 2027 VEX U Open'), findsOneWidget);

      // Open dialog and pick "Past events" preset -> shows only past events
      await tester.tap(find.byKey(const Key('event_date_filter_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('date_preset_past_events')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('date_filter_apply_button')));
      await tester.pumpAndSettle();

      expect(find.text('Until 5 Dec 2026'), findsOneWidget);
      expect(find.text('Historic 2025 Autumn Scrimmage'), findsOneWidget);
      expect(find.text('Past November 2026 IQ Qualifier'), findsOneWidget);
      expect(find.text('December Today Tournament'), findsNothing);

      // Open dialog and pick "Next 30 days" -> excludes February 2027
      await tester.tap(find.byKey(const Key('event_date_filter_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('date_preset_next_30_days')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('date_filter_apply_button')));
      await tester.pumpAndSettle();

      expect(find.text('6 Dec 2026 – 5 Jan 2027'), findsOneWidget);
      expect(find.text('December Today Tournament'), findsOneWidget);
      expect(find.text('Mid-December IQ Challenge'), findsOneWidget);
      expect(find.text('February 2027 VEX U Open'), findsNothing);

      // Clear End Date in dialog -> restores open-ended upcoming events
      await tester.tap(find.byKey(const Key('event_date_filter_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('date_filter_clear_end_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('date_filter_apply_button')));
      await tester.pumpAndSettle();

      expect(find.text('From 6 Dec 2026'), findsOneWidget);
      expect(find.text('February 2027 VEX U Open'), findsOneWidget);

      // Pick custom start date (1 Nov 2026) via start date picker
      await tester.tap(find.byKey(const Key('event_date_filter_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('date_filter_start_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('date_filter_apply_button')));
      await tester.pumpAndSettle();

      expect(find.text('From 1 Nov 2026'), findsOneWidget);
      expect(find.text('Past November 2026 IQ Qualifier'), findsOneWidget);
      expect(find.text('Historic 2025 Autumn Scrimmage'), findsNothing);

      // Tap Clear -> resets back to default (From 6 Dec 2026) and hides older events
      await tester.tap(find.byKey(const Key('clear_filters_button')));
      await tester.pumpAndSettle();
      expect(
        container.read(eventDateFilterProvider),
        equals(EventDateFilter.defaultForToday(fixedToday)),
      );
      expect(find.text('From 6 Dec 2026'), findsOneWidget);
      expect(find.text('Past November 2026 IQ Qualifier'), findsNothing);
    });

    testWidgets(
        'Date range calendar picker and narrow 360px viewport work without overflow',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final authBackend = InMemoryAuthBackend(
        initialSession: alexSession,
        initialProfile: alexVolunteer,
      );
      addTearDown(authBackend.dispose);

      final container = ProviderContainer(
        overrides: [
          calendarClockProvider.overrideWithValue(() => fixedToday),
          authBackendProvider.overrideWithValue(authBackend),
          otpAuthApiClientProvider.overrideWithValue(
            OtpAuthApiClient(httpClient: offlineClient),
          ),
          signupStoreProvider.overrideWithValue(InMemorySignupStore()),
          vexEventsServiceProvider
              .overrideWithValue(VexEventsService(client: buildDatedEventsClient())),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const RoboVolunteersApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('filter_group_date_range')), findsOneWidget);

      final filterGroupCenter =
          tester.getCenter(find.byKey(const Key('filter_group_date_range')));
      expect((filterGroupCenter.dx - 180.0).abs(), lessThan(2.0));

      // Open dialog on narrow viewport and launch showDateRangePicker
      await tester.tap(find.byKey(const Key('event_date_filter_button')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(
        find.byKey(const Key('date_filter_open_range_picker_button')),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Select Dec 6 .. Dec 20 in December 2026
      await tester.tap(find.text('6').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('20').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('date_filter_apply_button')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('6 Dec – 20 Dec 2026'), findsOneWidget);
      expect(find.text('December Today Tournament'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Mid-December IQ Challenge'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Mid-December IQ Challenge'), findsOneWidget);
      expect(find.text('February 2027 VEX U Open'), findsNothing);
    });
  });
}
