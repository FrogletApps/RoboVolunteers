import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/event_model.dart';
import '../services/vex_events_service.dart';
import '../utils/calendar_utils.dart';
import '../../auth_invites/state/auth_provider.dart';
import '../../volunteering/state/volunteering_provider.dart';

enum EventsViewMode {
  list,
  calendar,
}

const String kMyEventsFilter = 'My Events';
const String kConfirmedFilter = 'Confirmed';
const String kAvailableFilter = 'Available';

/// Group 1: Event type / program filter options
const List<String> kEventTypeFilterOptions = [
  'All',
  'VEX V5',
  'VEX IQ',
  'VEX U',
];

/// Group 2: User signup / status filter options
const List<String> kSignupStatusFilterOptions = [
  kMyEventsFilter,
  kConfirmedFilter,
  kAvailableFilter,
];

final vexEventsServiceProvider = Provider<VexEventsService>((ref) {
  return VexEventsService();
});

/// Injectable clock for deterministic calendar date calculations in tests.
final calendarClockProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

class EventsViewModeNotifier extends Notifier<EventsViewMode> {
  @override
  EventsViewMode build() => EventsViewMode.list;

  void setMode(EventsViewMode mode) => state = mode;
}

final eventsViewModeProvider =
    NotifierProvider<EventsViewModeNotifier, EventsViewMode>(
  EventsViewModeNotifier.new,
);

class CalendarVisibleMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = ref.watch(calendarClockProvider)();
    return normalizeCalendarMonth(now);
  }

  void setMonth(DateTime month) {
    state = normalizeCalendarMonth(month);
  }

  void previousMonth() {
    state = DateTime.utc(state.year, state.month - 1, 1);
  }

  void nextMonth() {
    state = DateTime.utc(state.year, state.month + 1, 1);
  }
}

final calendarVisibleMonthProvider =
    NotifierProvider<CalendarVisibleMonthNotifier, DateTime>(
  CalendarVisibleMonthNotifier.new,
);

class CalendarSelectedDateNotifier extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  void selectDate(DateTime? date) {
    state = date == null ? null : normalizeCalendarDate(date);
  }
}

final calendarSelectedDateProvider =
    NotifierProvider<CalendarSelectedDateNotifier, DateTime?>(
  CalendarSelectedDateNotifier.new,
);

class SelectedProgramFilterNotifier extends Notifier<String> {
  @override
  String build() => 'All';

  void setProgram(String program) => state = program;
}

final selectedProgramFilterProvider =
    NotifierProvider<SelectedProgramFilterNotifier, String>(
  SelectedProgramFilterNotifier.new,
);

class SelectedSignupFilterNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setFilter(String? filter) => state = filter;
}

final selectedSignupFilterProvider =
    NotifierProvider<SelectedSignupFilterNotifier, String?>(
  SelectedSignupFilterNotifier.new,
);

class EventSearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String query) => state = query;
}

final eventSearchQueryProvider =
    NotifierProvider<EventSearchQueryNotifier, String>(
  EventSearchQueryNotifier.new,
);

@immutable
class EventDateFilter {
  final DateTime? startDate;
  final DateTime? endDate;

  const EventDateFilter({
    this.startDate,
    this.endDate,
  });

  factory EventDateFilter.defaultForToday(DateTime today) => EventDateFilter(
        startDate: normalizeCalendarDate(today),
        endDate: null,
      );

  bool isDefaultFor(DateTime today) =>
      startDate == normalizeCalendarDate(today) && endDate == null;

  bool get hasAnyBound => startDate != null || endDate != null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EventDateFilter &&
          runtimeType == other.runtimeType &&
          startDate == other.startDate &&
          endDate == other.endDate;

  @override
  int get hashCode => Object.hash(startDate, endDate);
}

class EventDateFilterNotifier extends Notifier<EventDateFilter> {
  @override
  EventDateFilter build() {
    final today = ref.watch(calendarClockProvider)();
    return EventDateFilter.defaultForToday(today);
  }

  void setDateRange({DateTime? startDate, DateTime? endDate}) {
    var normalizedStart =
        startDate != null ? normalizeCalendarDate(startDate) : null;
    var normalizedEnd =
        endDate != null ? normalizeCalendarDate(endDate) : null;
    if (normalizedStart != null &&
        normalizedEnd != null &&
        normalizedEnd.isBefore(normalizedStart)) {
      final swapped = normalizedStart;
      normalizedStart = normalizedEnd;
      normalizedEnd = swapped;
    }
    state = EventDateFilter(
      startDate: normalizedStart,
      endDate: normalizedEnd,
    );
  }

  void setStartDate(DateTime? startDate) {
    final normalizedStart =
        startDate != null ? normalizeCalendarDate(startDate) : null;
    var nextEnd = state.endDate;
    if (normalizedStart != null &&
        nextEnd != null &&
        nextEnd.isBefore(normalizedStart)) {
      nextEnd = normalizedStart;
    }
    state = EventDateFilter(
      startDate: normalizedStart,
      endDate: nextEnd,
    );
  }

  void setEndDate(DateTime? endDate) {
    final normalizedEnd =
        endDate != null ? normalizeCalendarDate(endDate) : null;
    var nextStart = state.startDate;
    if (normalizedEnd != null &&
        nextStart != null &&
        nextStart.isAfter(normalizedEnd)) {
      nextStart = normalizedEnd;
    }
    state = EventDateFilter(
      startDate: nextStart,
      endDate: normalizedEnd,
    );
  }

  void resetToDefault() {
    final today = ref.read(calendarClockProvider)();
    state = EventDateFilter.defaultForToday(today);
  }

  void clearDates() {
    state = const EventDateFilter(startDate: null, endDate: null);
  }
}

final eventDateFilterProvider =
    NotifierProvider<EventDateFilterNotifier, EventDateFilter>(
  EventDateFilterNotifier.new,
);

/// Reset all active event filters and search back to showing default events
void clearAllEventFilters(WidgetRef ref) {
  ref.read(selectedProgramFilterProvider.notifier).setProgram('All');
  ref.read(selectedSignupFilterProvider.notifier).setFilter(null);
  ref.read(eventSearchQueryProvider.notifier).setQuery('');
  ref.read(eventDateFilterProvider.notifier).resetToDefault();
}

final ukEventsListProvider = FutureProvider<List<EventModel>>((ref) async {
  final service = ref.watch(vexEventsServiceProvider);
  final isAuthenticated = ref.watch(isAuthenticatedProvider);
  final selectedProgram = ref.watch(selectedProgramFilterProvider);
  final selectedSignupFilter =
      isAuthenticated ? ref.watch(selectedSignupFilterProvider) : null;
  final query = ref.watch(eventSearchQueryProvider);
  final dateFilter = ref.watch(eventDateFilterProvider);
  final cleanQuery = query.isEmpty ? null : query;
  final cleanProgram = selectedProgram == 'All' ? null : selectedProgram;

  if (selectedSignupFilter != null) {
    final mySignups = await ref.watch(myVolunteerSignupsProvider.future);
    final matchingSignups = mySignups.where((s) {
      if (selectedSignupFilter == kConfirmedFilter) {
        return s.isConfirmed;
      }
      if (selectedSignupFilter == kAvailableFilter) {
        return s.isAvailable;
      }
      return true; // 'My Events' includes both Confirmed and Available
    });
    final signedUpSkus = matchingSignups.map((s) => s.sku).toSet();
    return service.searchEventsBySkus(
      skus: signedUpSkus,
      program: cleanProgram,
      query: cleanQuery,
      startDate: dateFilter.startDate,
      endDate: dateFilter.endDate,
    );
  }

  return service.searchUkEvents(
    program: cleanProgram,
    query: cleanQuery,
    startDate: dateFilter.startDate,
    endDate: dateFilter.endDate,
    includeAllSeasons: dateFilter.startDate == null,
  );
});

/// Resolves a single event by SKU (reusing already-loaded events when present,
/// otherwise fetching directly by SKU for deep links and browser refreshes).
final eventBySkuProvider =
    FutureProvider.family<EventModel?, String>((ref, rawSku) async {
  final normalizedSku = rawSku.trim().toUpperCase();
  if (normalizedSku.isEmpty) return null;

  final cachedEvents = ref.read(ukEventsListProvider).asData?.value;
  if (cachedEvents != null) {
    for (final event in cachedEvents) {
      if (event.sku.trim().toUpperCase() == normalizedSku) {
        return event;
      }
    }
  }

  final service = ref.watch(vexEventsServiceProvider);
  final matches = await service.searchEventsBySkus(skus: {normalizedSku});
  for (final event in matches) {
    if (event.sku.trim().toUpperCase() == normalizedSku) {
      return event;
    }
  }
  return matches.isNotEmpty ? matches.first : null;
});
