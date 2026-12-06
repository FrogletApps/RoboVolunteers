import 'package:flutter/foundation.dart';
import '../models/event_model.dart';

/// Inclusive normalized UTC calendar date range for an [EventModel].
@immutable
class EventDateSpan {
  final EventModel event;

  /// Normalized UTC date (`00:00:00Z`) on which the event starts.
  final DateTime start;

  /// Normalized UTC date (`00:00:00Z`) on which the event ends (`end >= start`).
  final DateTime end;

  const EventDateSpan({
    required this.event,
    required this.start,
    required this.end,
  });

  /// Inclusive number of calendar days spanned by this event.
  int get durationDays => end.difference(start).inDays + 1;

  /// Returns true if [day] (normalized by year/month/day) falls within `[start, end]`.
  bool occursOn(DateTime day) {
    final d = normalizeCalendarDate(day);
    return !d.isBefore(start) && !d.isAfter(end);
  }

  /// Returns true if this event overlaps `[rangeStart, rangeEnd]` (inclusive).
  bool overlapsRange(DateTime rangeStart, DateTime rangeEnd) {
    final s = normalizeCalendarDate(rangeStart);
    final e = normalizeCalendarDate(rangeEnd);
    return !end.isBefore(s) && !start.isAfter(e);
  }
}

/// Monday-first monthly grid structure (4 to 6 week rows of 7 UTC dates each).
@immutable
class CalendarMonthGrid {
  /// Normalized first day of the represented month (`DateTime.utc(year, month, 1)`).
  final DateTime monthStart;

  /// Normalized last day of the represented month.
  final DateTime monthEnd;

  /// Monday on or before [monthStart].
  final DateTime gridStart;

  /// Sunday on or after [monthEnd].
  final DateTime gridEnd;

  /// List of week rows; each week has exactly 7 dates from Monday (index 0) to Sunday (index 6).
  final List<List<DateTime>> weeks;

  const CalendarMonthGrid({
    required this.monthStart,
    required this.monthEnd,
    required this.gridStart,
    required this.gridEnd,
    required this.weeks,
  });

  bool containsInMonth(DateTime day) =>
      day.year == monthStart.year && day.month == monthStart.month;
}

/// Horizontal spanning bar placement for an event within a single 7-day week row.
@immutable
class WeekEventSegment {
  final EventDateSpan span;

  /// Zero-based start column (`0` = Monday .. `6` = Sunday).
  final int startCol;

  /// Zero-based inclusive end column (`startCol <= endCol <= 6`).
  final int endCol;

  /// Zero-based vertical lane index within the week row.
  final int lane;

  /// True when the event started prior to Monday of this week row.
  final bool continuesBefore;

  /// True when the event continues after Sunday of this week row.
  final bool continuesAfter;

  const WeekEventSegment({
    required this.span,
    required this.startCol,
    required this.endCol,
    required this.lane,
    required this.continuesBefore,
    required this.continuesAfter,
  });

  EventModel get event => span.event;

  int get spanColumns => endCol - startCol + 1;
}

/// Computed event bar lanes and per-column overflow counts for one week row.
@immutable
class WeekEventLayout {
  final List<WeekEventSegment> visibleSegments;

  /// Number of hidden events (`lane >= maxVisibleLanes`) for each day column `0..6`.
  final List<int> overflowCountByCol;

  /// Maximum lane count used among [visibleSegments] (`0..maxVisibleLanes`).
  final int visibleLaneCount;

  const WeekEventLayout({
    required this.visibleSegments,
    required this.overflowCountByCol,
    required this.visibleLaneCount,
  });
}

final RegExp _isoDatePrefixRegex = RegExp(r'^(\d{4})-(\d{2})-(\d{2})');

/// Strips time and timezone offsets to a pure calendar date (`DateTime.utc(y, m, d)`),
/// avoiding Daylight Saving Time (BST/GMT) arithmetic drift.
DateTime normalizeCalendarDate(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

/// Normalizes [date] to the first day of its month (`DateTime.utc(y, m, 1)`).
DateTime normalizeCalendarMonth(DateTime date) =>
    DateTime.utc(date.year, date.month, 1);

/// Parses an ISO-8601 date or timestamp string into a pure UTC calendar date
/// without shifting midnight timestamps across local timezones.
DateTime? tryParseEventCalendarDate(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;

  final match = _isoDatePrefixRegex.firstMatch(trimmed);
  if (match != null) {
    final year = int.tryParse(match.group(1)!);
    final month = int.tryParse(match.group(2)!);
    final day = int.tryParse(match.group(3)!);
    if (year != null &&
        month != null &&
        day != null &&
        month >= 1 &&
        month <= 12 &&
        day >= 1 &&
        day <= 31) {
      return DateTime.utc(year, month, day);
    }
  }

  final parsed = DateTime.tryParse(trimmed);
  if (parsed == null) return null;
  return DateTime.utc(parsed.year, parsed.month, parsed.day);
}

/// Extracts a normalized [EventDateSpan] from [event], or null if [EventModel.startDate]
/// cannot be parsed.
EventDateSpan? resolveEventDateSpan(EventModel event) {
  final start = tryParseEventCalendarDate(event.startDate);
  if (start == null) return null;
  final parsedEnd = tryParseEventCalendarDate(event.endDate);
  final end = (parsedEnd == null || parsedEnd.isBefore(start)) ? start : parsedEnd;
  return EventDateSpan(event: event, start: start, end: end);
}

/// Resolves all valid [EventDateSpan]s from [events] in deterministic chronological order.
List<EventDateSpan> resolveEventDateSpans(Iterable<EventModel> events) {
  final spans = <EventDateSpan>[];
  for (final event in events) {
    final span = resolveEventDateSpan(event);
    if (span != null) {
      spans.add(span);
    }
  }
  spans.sort(compareEventSpans);
  return spans;
}

/// Deterministic comparator: earlier start first, longer multi-day events first,
/// then case-insensitive name, then SKU.
int compareEventSpans(EventDateSpan a, EventDateSpan b) {
  final startCmp = a.start.compareTo(b.start);
  if (startCmp != 0) return startCmp;

  final durationCmp = b.durationDays.compareTo(a.durationDays);
  if (durationCmp != 0) return durationCmp;

  final nameCmp =
      a.event.name.toLowerCase().compareTo(b.event.name.toLowerCase());
  if (nameCmp != 0) return nameCmp;

  return a.event.sku.compareTo(b.event.sku);
}

/// Builds a Monday-first [CalendarMonthGrid] for the month of [month].
CalendarMonthGrid buildMonthGrid(DateTime month) {
  final monthStart = DateTime.utc(month.year, month.month, 1);
  final monthEnd = DateTime.utc(month.year, month.month + 1, 0);

  final leadingOffset = monthStart.weekday - DateTime.monday;
  final gridStart = DateTime.utc(month.year, month.month, 1 - leadingOffset);

  final trailingOffset = DateTime.sunday - monthEnd.weekday;
  final gridEnd = DateTime.utc(
    monthEnd.year,
    monthEnd.month,
    monthEnd.day + trailingOffset,
  );

  final totalDays = gridEnd.difference(gridStart).inDays + 1;
  final weekCount = totalDays ~/ 7;
  final weeks = List<List<DateTime>>.generate(weekCount, (weekIdx) {
    return List<DateTime>.generate(7, (dayIdx) {
      return DateTime.utc(
        gridStart.year,
        gridStart.month,
        gridStart.day + weekIdx * 7 + dayIdx,
      );
    });
  });

  return CalendarMonthGrid(
    monthStart: monthStart,
    monthEnd: monthEnd,
    gridStart: gridStart,
    gridEnd: gridEnd,
    weeks: weeks,
  );
}

/// Computes horizontal event lanes and per-day overflow counts for a 7-day [weekDays] row.
WeekEventLayout layoutWeekEvents({
  required List<DateTime> weekDays,
  required List<EventDateSpan> spans,
  int maxVisibleLanes = 3,
}) {
  assert(weekDays.length == 7, 'weekDays must contain exactly 7 days.');
  final weekStart = normalizeCalendarDate(weekDays.first);
  final weekEnd = normalizeCalendarDate(weekDays.last);

  final overlapping = spans
      .where((s) => s.overlapsRange(weekStart, weekEnd))
      .toList();

  final rawSegments = <({
    EventDateSpan span,
    int startCol,
    int endCol,
    bool continuesBefore,
    bool continuesAfter,
  })>[];

  for (final span in overlapping) {
    final continuesBefore = span.start.isBefore(weekStart);
    final continuesAfter = span.end.isAfter(weekEnd);
    final clampedStart = continuesBefore ? weekStart : span.start;
    final clampedEnd = continuesAfter ? weekEnd : span.end;
    final startCol = clampedStart.difference(weekStart).inDays.clamp(0, 6);
    final endCol = clampedEnd.difference(weekStart).inDays.clamp(startCol, 6);
    rawSegments.add((
      span: span,
      startCol: startCol,
      endCol: endCol,
      continuesBefore: continuesBefore,
      continuesAfter: continuesAfter,
    ));
  }

  rawSegments.sort((a, b) {
    final colCmp = a.startCol.compareTo(b.startCol);
    if (colCmp != 0) return colCmp;
    final spanA = a.endCol - a.startCol + 1;
    final spanB = b.endCol - b.startCol + 1;
    final lenCmp = spanB.compareTo(spanA);
    if (lenCmp != 0) return lenCmp;
    return compareEventSpans(a.span, b.span);
  });

  // Track last occupied column for each lane (-1 means completely free)
  final laneLastCol = <int>[];
  final visibleSegments = <WeekEventSegment>[];
  final overflowCountByCol = List<int>.filled(7, 0);
  var maxUsedVisibleLane = -1;

  for (final seg in rawSegments) {
    var assignedLane = -1;
    for (var lane = 0; lane < laneLastCol.length; lane++) {
      if (laneLastCol[lane] < seg.startCol) {
        assignedLane = lane;
        laneLastCol[lane] = seg.endCol;
        break;
      }
    }
    if (assignedLane == -1) {
      assignedLane = laneLastCol.length;
      laneLastCol.add(seg.endCol);
    }

    if (assignedLane < maxVisibleLanes) {
      visibleSegments.add(
        WeekEventSegment(
          span: seg.span,
          startCol: seg.startCol,
          endCol: seg.endCol,
          lane: assignedLane,
          continuesBefore: seg.continuesBefore,
          continuesAfter: seg.continuesAfter,
        ),
      );
      if (assignedLane > maxUsedVisibleLane) {
        maxUsedVisibleLane = assignedLane;
      }
    } else {
      for (var c = seg.startCol; c <= seg.endCol; c++) {
        overflowCountByCol[c]++;
      }
    }
  }

  return WeekEventLayout(
    visibleSegments: visibleSegments,
    overflowCountByCol: overflowCountByCol,
    visibleLaneCount: maxUsedVisibleLane + 1,
  );
}

/// Returns all events occurring on [day], sorted chronologically.
List<EventModel> eventsForDay(List<EventDateSpan> spans, DateTime day) {
  final target = normalizeCalendarDate(day);
  return spans.where((s) => s.occursOn(target)).map((s) => s.event).toList();
}

/// Returns all events overlapping [month], sorted chronologically.
List<EventModel> eventsForMonth(List<EventDateSpan> spans, DateTime month) {
  final monthStart = DateTime.utc(month.year, month.month, 1);
  final monthEnd = DateTime.utc(month.year, month.month + 1, 0);
  return spans
      .where((s) => s.overlapsRange(monthStart, monthEnd))
      .map((s) => s.event)
      .toList();
}

/// Finds the nearest month (`DateTime.utc(year, month, 1)`) containing at least one
/// event when [referenceMonth] has none: prefers the earliest upcoming month after
/// [referenceMonth], falling back to the latest prior month before [referenceMonth].
DateTime? findNearestEventMonth(
  List<EventDateSpan> spans,
  DateTime referenceMonth,
) {
  if (spans.isEmpty) return null;
  final refStart = DateTime.utc(referenceMonth.year, referenceMonth.month, 1);
  final refEnd = DateTime.utc(referenceMonth.year, referenceMonth.month + 1, 0);

  if (spans.any((s) => s.overlapsRange(refStart, refEnd))) {
    return refStart;
  }

  DateTime? earliestAfter;
  DateTime? latestBefore;

  for (final span in spans) {
    if (span.start.isAfter(refEnd)) {
      final candidate = DateTime.utc(span.start.year, span.start.month, 1);
      if (earliestAfter == null || candidate.isBefore(earliestAfter)) {
        earliestAfter = candidate;
      }
    } else if (span.end.isBefore(refStart)) {
      final candidate = DateTime.utc(span.end.year, span.end.month, 1);
      if (latestBefore == null || candidate.isAfter(latestBefore)) {
        latestBefore = candidate;
      }
    }
  }

  return earliestAfter ?? latestBefore;
}

/// Chooses the default selected day when viewing [visibleMonth]:
/// - In the current month: selects [today] if an event occurs today, otherwise the next
///   upcoming event day in this month, otherwise the first event day in this month,
///   otherwise [today].
/// - In any other month: selects the first day in [visibleMonth] that has an event,
///   otherwise the 1st of [visibleMonth].
DateTime resolveDefaultSelectedDay({
  required DateTime visibleMonth,
  required List<EventDateSpan> spans,
  required DateTime today,
}) {
  final monthStart = DateTime.utc(visibleMonth.year, visibleMonth.month, 1);
  final monthEnd = DateTime.utc(visibleMonth.year, visibleMonth.month + 1, 0);
  final todayUtc = normalizeCalendarDate(today);
  final isCurrentMonth =
      todayUtc.year == monthStart.year && todayUtc.month == monthStart.month;

  final monthSpans =
      spans.where((s) => s.overlapsRange(monthStart, monthEnd)).toList();

  if (monthSpans.isEmpty) {
    return isCurrentMonth ? todayUtc : monthStart;
  }

  if (isCurrentMonth) {
    if (monthSpans.any((s) => s.occursOn(todayUtc))) {
      return todayUtc;
    }

    DateTime? nextUpcomingInMonth;
    for (final span in monthSpans) {
      if (!span.end.isBefore(todayUtc)) {
        final candidate =
            span.start.isBefore(todayUtc) ? todayUtc : span.start;
        if (nextUpcomingInMonth == null ||
            candidate.isBefore(nextUpcomingInMonth)) {
          nextUpcomingInMonth = candidate;
        }
      }
    }
    if (nextUpcomingInMonth != null) {
      return nextUpcomingInMonth;
    }
  }

  DateTime? earliestInMonth;
  for (final span in monthSpans) {
    final candidate =
        span.start.isBefore(monthStart) ? monthStart : span.start;
    if (earliestInMonth == null || candidate.isBefore(earliestInMonth)) {
      earliestInMonth = candidate;
    }
  }
  return earliestInMonth ?? (isCurrentMonth ? todayUtc : monthStart);
}

/// Formats a normalized date key `YYYY-MM-DD` used for deterministic widget test keys.
String formatCalendarDayKey(DateTime day) {
  final y = day.year.toString().padLeft(4, '0');
  final m = day.month.toString().padLeft(2, '0');
  final d = day.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}
