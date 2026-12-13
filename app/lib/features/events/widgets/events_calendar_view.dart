import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/sku_utils.dart';
import '../../auth_invites/state/auth_provider.dart';
import '../../volunteering/models/signup_model.dart';
import '../../volunteering/state/volunteering_provider.dart';
import '../models/event_model.dart';
import '../state/events_provider.dart';
import '../utils/calendar_utils.dart';
import 'event_card.dart';

/// Responsive monthly calendar layout for RoboVolunteers tournaments.
///
/// - On wide viewports (`>= 760px`): renders a 7-column monthly grid with
///   multi-day spanning clickable event bars, `+N more` overflow indicators,
///   and an expandable selected-day details panel.
/// - On compact/mobile viewports (`< 760px`): renders a compact monthly grid
///   with program-colored event dots, volunteer status indicators, and a live
///   selected-day [EventCard] list directly below.
class EventsCalendarView extends ConsumerWidget {
  final List<EventModel> events;
  final String emptyTitle;
  final String emptySubtitle;
  final Future<void> Function() onRefresh;

  const EventsCalendarView({
    super.key,
    required this.events,
    required this.emptyTitle,
    required this.emptySubtitle,
    required this.onRefresh,
  });

  /// Viewport width threshold switching from compact dot grid + day cards to
  /// desktop monthly grid with spanning event bars.
  static const double kWideCalendarBreakpoint = 760.0;

  static const List<String> _weekdayLabels = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static Color _readableBarTextColor(Color progColor, bool isDark) {
    if (isDark) {
      return Color.lerp(progColor, Colors.white, 0.62)!;
    }
    return Color.lerp(progColor, Colors.black, 0.25)!;
  }

  Future<void> _openEventRoster(
    BuildContext context,
    WidgetRef ref,
    EventModel event,
  ) async {
    await AppRouter.pushEvent(context, event);
    if (context.mounted) {
      final mode = ref.read(eventsViewModeProvider);
      AppRouter.updateBrowserUrl(
        mode == EventsViewMode.calendar ? AppRoutes.calendar : AppRoutes.home,
      );
    }
  }

  void _goToPreviousMonth(WidgetRef ref) {
    ref.read(calendarVisibleMonthProvider.notifier).previousMonth();
    ref.read(calendarSelectedDateProvider.notifier).selectDate(null);
  }

  void _goToNextMonth(WidgetRef ref) {
    ref.read(calendarVisibleMonthProvider.notifier).nextMonth();
    ref.read(calendarSelectedDateProvider.notifier).selectDate(null);
  }

  void _goToToday(WidgetRef ref, DateTime today, {required bool isCompact}) {
    ref.read(calendarVisibleMonthProvider.notifier).setMonth(today);
    ref
        .read(calendarSelectedDateProvider.notifier)
        .selectDate(isCompact ? today : null);
  }

  void _jumpToMonth(WidgetRef ref, DateTime targetMonth) {
    ref.read(calendarVisibleMonthProvider.notifier).setMonth(targetMonth);
    ref.read(calendarSelectedDateProvider.notifier).selectDate(null);
  }

  void _handleDayTap(
    WidgetRef ref,
    CalendarMonthGrid grid,
    DateTime day, {
    required bool isCompact,
    required DateTime? currentSelectedDate,
  }) {
    final normalized = normalizeCalendarDate(day);
    if (!grid.containsInMonth(normalized)) {
      ref.read(calendarVisibleMonthProvider.notifier).setMonth(normalized);
      ref.read(calendarSelectedDateProvider.notifier).selectDate(normalized);
      return;
    }
    if (!isCompact && currentSelectedDate == normalized) {
      ref.read(calendarSelectedDateProvider.notifier).selectDate(null);
      return;
    }
    ref.read(calendarSelectedDateProvider.notifier).selectDate(normalized);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAuthenticated = ref.watch(isAuthenticatedProvider);
    final visibleMonth = ref.watch(calendarVisibleMonthProvider);
    final explicitSelectedDate = ref.watch(calendarSelectedDateProvider);
    final today = normalizeCalendarDate(ref.watch(calendarClockProvider)());
    final mySignups = isAuthenticated
        ? (ref.watch(myVolunteerSignupsProvider).asData?.value ?? const [])
        : const <EventSignupModel>[];

    final mySignupBySku = <String, EventSignupModel>{
      for (final signup in mySignups)
        signup.sku.trim().toUpperCase(): signup,
    };

    final spans = resolveEventDateSpans(events);
    final grid = buildMonthGrid(visibleMonth);
    final monthEvents = eventsForMonth(spans, visibleMonth);
    final nearestEventMonth = (events.isNotEmpty && monthEvents.isEmpty)
        ? findNearestEventMonth(spans, visibleMonth)
        : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= kWideCalendarBreakpoint;
        final isCompact = !isWide;

        final effectiveSelectedDay = isCompact
            ? (explicitSelectedDate != null &&
                    grid.containsInMonth(explicitSelectedDate)
                ? explicitSelectedDate
                : resolveDefaultSelectedDay(
                    visibleMonth: visibleMonth,
                    spans: spans,
                    today: today,
                  ))
            : explicitSelectedDate;

        return RefreshIndicator(
          onRefresh: onRefresh,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1160),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildMonthHeaderAndLegend(
                      context,
                      ref: ref,
                      visibleMonth: visibleMonth,
                      monthEventCount: monthEvents.length,
                      today: today,
                      isCompact: isCompact,
                      isAuthenticated: isAuthenticated,
                    ),
                    if (events.isEmpty) ...[
                      const SizedBox(height: 10),
                      _buildGlobalEmptyBanner(context),
                    ] else if (nearestEventMonth != null) ...[
                      const SizedBox(height: 10),
                      _buildJumpToNearestMonthBanner(
                        context,
                        ref: ref,
                        visibleMonth: visibleMonth,
                        nearestMonth: nearestEventMonth,
                      ),
                    ],
                    const SizedBox(height: 10),
                    GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onHorizontalDragEnd: (details) {
                        final velocity = details.primaryVelocity ?? 0;
                        if (velocity < -250) {
                          _goToNextMonth(ref);
                        } else if (velocity > 250) {
                          _goToPreviousMonth(ref);
                        }
                      },
                      child: isWide
                          ? _buildWideMonthGrid(
                              context,
                              ref: ref,
                              grid: grid,
                              spans: spans,
                              today: today,
                              selectedDate: effectiveSelectedDay,
                              mySignupBySku: mySignupBySku,
                              isAuthenticated: isAuthenticated,
                            )
                          : _buildCompactMonthGrid(
                              context,
                              ref: ref,
                              grid: grid,
                              spans: spans,
                              today: today,
                              selectedDate: effectiveSelectedDay!,
                              explicitSelectedDate: explicitSelectedDate,
                              mySignupBySku: mySignupBySku,
                            ),
                    ),
                    if (effectiveSelectedDay != null) ...[
                      const SizedBox(height: 14),
                      _buildSelectedDaySection(
                        context,
                        ref: ref,
                        selectedDay: effectiveSelectedDay,
                        dayEvents: eventsForDay(spans, effectiveSelectedDay),
                        showCloseButton: isWide,
                      ),
                    ],
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMonthHeaderAndLegend(
    BuildContext context, {
    required WidgetRef ref,
    required DateTime visibleMonth,
    required int monthEventCount,
    required DateTime today,
    required bool isCompact,
    required bool isAuthenticated,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final displayDate = DateTime(visibleMonth.year, visibleMonth.month, 1);
    final monthLabel = DateFormat('MMMM yyyy').format(displayDate);
    final isViewingTodayMonth =
        visibleMonth.year == today.year && visibleMonth.month == today.month;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  key: const Key('calendar_prev_month_button'),
                  icon: const Icon(Icons.chevron_left_rounded),
                  tooltip: 'Previous month',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _goToPreviousMonth(ref),
                ),
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        monthLabel,
                        key: const Key('calendar_month_title'),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$monthEventCount ${monthEventCount == 1 ? 'event' : 'events'}',
                          key: const Key('calendar_month_event_count'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: const Key('calendar_next_month_button'),
                  icon: const Icon(Icons.chevron_right_rounded),
                  tooltip: 'Next month',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _goToNextMonth(ref),
                ),
                const SizedBox(width: 4),
                OutlinedButton(
                  key: const Key('calendar_today_button'),
                  onPressed: () =>
                      _goToToday(ref, today, isCompact: isCompact),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    side: BorderSide(
                      color: isViewingTodayMonth
                          ? colorScheme.outlineVariant
                          : colorScheme.primary,
                    ),
                  ),
                  child: const Text(
                    'Today',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 14,
              runSpacing: 6,
              children: [
                _buildLegendDot(
                  context,
                  color: getProgramColor('V5RC'),
                  label: 'VEX V5',
                ),
                _buildLegendDot(
                  context,
                  color: getProgramColor('VIQRC'),
                  label: 'VEX IQ',
                ),
                _buildLegendDot(
                  context,
                  color: getProgramColor('VEX U'),
                  label: 'VEX U',
                ),
                if (isAuthenticated) ...[
                  _buildLegendIcon(
                    context,
                    icon: Icons.check_circle_rounded,
                    color: AppTheme.statusConfirmed,
                    label: 'Confirmed',
                  ),
                  _buildLegendIcon(
                    context,
                    icon: Icons.event_available_rounded,
                    color: AppTheme.statusAvailable,
                    label: 'Available',
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendDot(
    BuildContext context, {
    required Color color,
    required String label,
  }) {
    final onSurfaceVariant = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: onSurfaceVariant,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildLegendIcon(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String label,
  }) {
    final onSurfaceVariant = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: onSurfaceVariant,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildGlobalEmptyBanner(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      key: const Key('calendar_empty_events_banner'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(
              Icons.event_busy,
              size: 28,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    emptyTitle,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    emptySubtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildJumpToNearestMonthBanner(
    BuildContext context, {
    required WidgetRef ref,
    required DateTime visibleMonth,
    required DateTime nearestMonth,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final visibleLabel = DateFormat('MMMM yyyy')
        .format(DateTime(visibleMonth.year, visibleMonth.month, 1));
    final targetLabel = DateFormat('MMMM yyyy')
        .format(DateTime(nearestMonth.year, nearestMonth.month, 1));

    return Card(
      key: const Key('calendar_jump_to_events_banner'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'No matching events in $visibleLabel.',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            TextButton.icon(
              key: const Key('calendar_jump_to_events_button'),
              onPressed: () => _jumpToMonth(ref, nearestMonth),
              icon: const Icon(Icons.calendar_month_outlined, size: 16),
              label: Text(
                'Jump to $targetLabel',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWideMonthGrid(
    BuildContext context, {
    required WidgetRef ref,
    required CalendarMonthGrid grid,
    required List<EventDateSpan> spans,
    required DateTime today,
    required DateTime? selectedDate,
    required Map<String, EventSignupModel> mySignupBySku,
    required bool isAuthenticated,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = isDark
        ? const Color(0xFF334155)
        : const Color(0xFFE2E8F0);

    const dayHeaderHeight = 30.0;
    const laneHeight = 24.0;
    const laneGap = 4.0;
    const maxVisibleLanes = 3;

    return Card(
      key: const Key('calendar_wide_month_grid'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Weekday header
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(
                alpha: isDark ? 0.55 : 0.65,
              ),
              border: Border(bottom: BorderSide(color: borderColor)),
            ),
            child: Row(
              children: [
                for (var i = 0; i < _weekdayLabels.length; i++)
                  Expanded(
                    child: Center(
                      child: Text(
                        _weekdayLabels[i],
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: i >= 5
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Week rows
          for (var weekIndex = 0;
              weekIndex < grid.weeks.length;
              weekIndex++) ...[
            Builder(
              builder: (context) {
                final weekDays = grid.weeks[weekIndex];
                final weekLayout = layoutWeekEvents(
                  weekDays: weekDays,
                  spans: spans,
                  maxVisibleLanes: maxVisibleLanes,
                );
                final hasOverflow =
                    weekLayout.overflowCountByCol.any((c) => c > 0);
                final reservedLanes = weekLayout.visibleLaneCount < 3
                    ? 3
                    : weekLayout.visibleLaneCount;
                final rowHeight = dayHeaderHeight +
                    reservedLanes * (laneHeight + laneGap) +
                    (hasOverflow ? 22.0 : 6.0);

                return Container(
                  height: rowHeight,
                  decoration: BoxDecoration(
                    border: weekIndex < grid.weeks.length - 1
                        ? Border(bottom: BorderSide(color: borderColor))
                        : null,
                  ),
                  child: LayoutBuilder(
                    builder: (context, rowConstraints) {
                      final colWidth = rowConstraints.maxWidth / 7.0;
                      return Stack(
                        children: [
                          // 1. Background day cells
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var col = 0; col < 7; col++)
                                Expanded(
                                  child: _buildWideDayCell(
                                    context,
                                    ref: ref,
                                    grid: grid,
                                    day: weekDays[col],
                                    colIndex: col,
                                    isToday: weekDays[col] == today,
                                    isSelected: weekDays[col] == selectedDate,
                                    currentSelectedDate: selectedDate,
                                    overflowCount:
                                        weekLayout.overflowCountByCol[col],
                                    borderColor: borderColor,
                                    isDark: isDark,
                                  ),
                                ),
                            ],
                          ),

                          // 2. Spanning tournament bars
                          for (final seg in weekLayout.visibleSegments)
                            Positioned(
                              left: seg.startCol * colWidth +
                                  (seg.continuesBefore ? 0.0 : 3.0),
                              width: (seg.spanColumns * colWidth -
                                      (seg.continuesBefore ? 0.0 : 3.0) -
                                      (seg.continuesAfter ? 0.0 : 3.0))
                                  .clamp(12.0, rowConstraints.maxWidth),
                              top: dayHeaderHeight +
                                  seg.lane * (laneHeight + laneGap),
                              height: laneHeight,
                              child: _buildWideEventBar(
                                context,
                                ref: ref,
                                segment: seg,
                                weekIndex: weekIndex,
                                segmentDay: weekDays[seg.startCol],
                                signup: mySignupBySku[
                                    seg.event.sku.trim().toUpperCase()],
                                isDark: isDark,
                                isAuthenticated: isAuthenticated,
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWideDayCell(
    BuildContext context, {
    required WidgetRef ref,
    required CalendarMonthGrid grid,
    required DateTime day,
    required int colIndex,
    required bool isToday,
    required bool isSelected,
    required DateTime? currentSelectedDate,
    required int overflowCount,
    required Color borderColor,
    required bool isDark,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final inMonth = grid.containsInMonth(day);
    final isWeekend = colIndex >= 5;
    final dayKey = formatCalendarDayKey(day);

    Color? cellBg;
    if (isSelected) {
      cellBg = colorScheme.primary.withValues(alpha: isDark ? 0.16 : 0.08);
    } else if (!inMonth) {
      cellBg = colorScheme.surfaceContainerHighest.withValues(
        alpha: isDark ? 0.28 : 0.45,
      );
    } else if (isWeekend) {
      cellBg = colorScheme.surfaceContainerHighest.withValues(
        alpha: isDark ? 0.12 : 0.22,
      );
    }

    return Material(
      color: cellBg ?? Colors.transparent,
      child: InkWell(
        key: Key('calendar_day_$dayKey'),
        onTap: () => _handleDayTap(
          ref,
          grid,
          day,
          isCompact: false,
          currentSelectedDate: currentSelectedDate,
        ),
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              right: colIndex < 6
                  ? BorderSide(color: borderColor)
                  : BorderSide.none,
              top: isSelected
                  ? BorderSide(color: colorScheme.primary, width: 2)
                  : BorderSide.none,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Container(
                    key: isToday ? const Key('calendar_today_badge') : null,
                    padding: EdgeInsets.symmetric(
                      horizontal: isToday ? 7 : 4,
                      vertical: 2,
                    ),
                    decoration: isToday
                        ? BoxDecoration(
                            color: colorScheme.primary,
                            borderRadius: BorderRadius.circular(999),
                          )
                        : null,
                    child: Text(
                      '${day.day}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isToday || isSelected
                            ? FontWeight.bold
                            : FontWeight.w500,
                        color: isToday
                            ? colorScheme.onPrimary
                            : inMonth
                                ? colorScheme.onSurface
                                : colorScheme.onSurfaceVariant
                                    .withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              if (overflowCount > 0)
                Align(
                  alignment: Alignment.bottomLeft,
                  child: InkWell(
                    key: Key('calendar_more_$dayKey'),
                    borderRadius: BorderRadius.circular(4),
                    onTap: () {
                      ref
                          .read(calendarSelectedDateProvider.notifier)
                          .selectDate(day);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      child: Text(
                        '+$overflowCount more',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWideEventBar(
    BuildContext context, {
    required WidgetRef ref,
    required WeekEventSegment segment,
    required int weekIndex,
    required DateTime segmentDay,
    required EventSignupModel? signup,
    required bool isDark,
    required bool isAuthenticated,
  }) {
    final event = segment.event;
    final progColor = getProgramColor(event.program);
    final textColor = _readableBarTextColor(progColor, isDark);

    final leftRadius =
        segment.continuesBefore ? Radius.zero : const Radius.circular(6);
    final rightRadius =
        segment.continuesAfter ? Radius.zero : const Radius.circular(6);
    final borderRadius = BorderRadius.horizontal(
      left: leftRadius,
      right: rightRadius,
    );

    final locationParts = [event.city, event.venue]
        .whereType<String>()
        .where((s) => s.trim().isNotEmpty)
        .toList();
    final signupLine = signup == null
        ? null
        : signup.isConfirmed
            ? 'Your status: Confirmed'
            : 'Your status: Available';
    final tooltipMessage = [
      '${event.program} • ${event.name}',
      formatEventDateRange(event.startDate, event.endDate),
      if (locationParts.isNotEmpty) locationParts.join(' — '),
      event.sku,
      if (signupLine != null) signupLine,
    ].join('\n');

    return Tooltip(
      message: tooltipMessage,
      waitDuration: const Duration(milliseconds: 350),
      child: Material(
        color: progColor.withValues(alpha: isDark ? 0.28 : 0.14),
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('calendar_event_bar_${event.sku}_w$weekIndex'),
          borderRadius: borderRadius,
          onTap: isAuthenticated
              ? () => _openEventRoster(context, ref, event)
              : () => ref
                  .read(calendarSelectedDateProvider.notifier)
                  .selectDate(segmentDay),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              border: Border.all(
                color: progColor.withValues(alpha: isDark ? 0.55 : 0.35),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                if (!segment.continuesBefore)
                  Container(
                    width: 3.5,
                    height: double.infinity,
                    color: progColor,
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(left: 2),
                    child: Icon(
                      Icons.chevron_left_rounded,
                      size: 13,
                      color: textColor,
                    ),
                  ),
                const SizedBox(width: 5),
                if (signup != null) ...[
                  Icon(
                    signup.isConfirmed
                        ? Icons.check_circle_rounded
                        : Icons.event_available_rounded,
                    size: 13,
                    color: signup.isConfirmed
                        ? AppTheme.statusConfirmed
                        : AppTheme.statusAvailable,
                  ),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Text(
                    event.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    ),
                  ),
                ),
                if (segment.continuesAfter)
                  Padding(
                    padding: const EdgeInsets.only(right: 2),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 13,
                      color: textColor,
                    ),
                  )
                else
                  const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompactMonthGrid(
    BuildContext context, {
    required WidgetRef ref,
    required CalendarMonthGrid grid,
    required List<EventDateSpan> spans,
    required DateTime today,
    required DateTime selectedDate,
    required DateTime? explicitSelectedDate,
    required Map<String, EventSignupModel> mySignupBySku,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = isDark
        ? const Color(0xFF334155)
        : const Color(0xFFE2E8F0);

    return Card(
      key: const Key('calendar_compact_month_grid'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Column(
          children: [
            // Weekday labels
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  for (var i = 0; i < _weekdayLabels.length; i++)
                    Expanded(
                      child: Center(
                        child: Text(
                          _weekdayLabels[i],
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: i >= 5
                                ? colorScheme.primary
                                : colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Divider(height: 1, color: borderColor),
            const SizedBox(height: 4),

            // Week rows
            for (final weekDays in grid.weeks)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    for (final day in weekDays)
                      Expanded(
                        child: _buildCompactDayCell(
                          context,
                          ref: ref,
                          grid: grid,
                          day: day,
                          dayEvents: eventsForDay(spans, day),
                          isToday: day == today,
                          isSelected: day == selectedDate,
                          explicitSelectedDate: explicitSelectedDate,
                          mySignupBySku: mySignupBySku,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactDayCell(
    BuildContext context, {
    required WidgetRef ref,
    required CalendarMonthGrid grid,
    required DateTime day,
    required List<EventModel> dayEvents,
    required bool isToday,
    required bool isSelected,
    required DateTime? explicitSelectedDate,
    required Map<String, EventSignupModel> mySignupBySku,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final inMonth = grid.containsInMonth(day);
    final dayKey = formatCalendarDayKey(day);

    var hasConfirmedSignup = false;
    var hasAvailableSignup = false;
    for (final e in dayEvents) {
      final s = mySignupBySku[e.sku.trim().toUpperCase()];
      if (s != null) {
        if (s.isConfirmed) hasConfirmedSignup = true;
        if (s.isAvailable) hasAvailableSignup = true;
      }
    }

    return InkWell(
      key: Key('calendar_day_$dayKey'),
      borderRadius: BorderRadius.circular(10),
      onTap: () => _handleDayTap(
        ref,
        grid,
        day,
        isCompact: true,
        currentSelectedDate: explicitSelectedDate,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              key: isToday ? const Key('calendar_today_badge') : null,
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? colorScheme.primary : Colors.transparent,
                border: isToday && !isSelected
                    ? Border.all(color: colorScheme.primary, width: 1.6)
                    : null,
              ),
              child: Text(
                '${day.day}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected || isToday || dayEvents.isNotEmpty
                      ? FontWeight.bold
                      : FontWeight.normal,
                  color: isSelected
                      ? colorScheme.onPrimary
                      : inMonth
                          ? colorScheme.onSurface
                          : colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.42),
                ),
              ),
            ),
            const SizedBox(height: 3),
            SizedBox(
              height: 10,
              child: dayEvents.isEmpty
                  ? const SizedBox.shrink()
                  : Column(
                      key: Key('calendar_dots_$dayKey'),
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0;
                                i < dayEvents.length && i < 3;
                                i++)
                              Container(
                                width: 5.5,
                                height: 5.5,
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 1),
                                decoration: BoxDecoration(
                                  color:
                                      getProgramColor(dayEvents[i].program),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            if (dayEvents.length > 3)
                              Padding(
                                padding: const EdgeInsets.only(left: 1),
                                child: Text(
                                  '+',
                                  style: TextStyle(
                                    fontSize: 8,
                                    height: 1,
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.primary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (hasConfirmedSignup || hasAvailableSignup)
                          Container(
                            margin: const EdgeInsets.only(top: 1.5),
                            width: 14,
                            height: 2,
                            decoration: BoxDecoration(
                              color: hasConfirmedSignup
                                  ? AppTheme.statusConfirmed
                                  : AppTheme.statusAvailable,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedDaySection(
    BuildContext context, {
    required WidgetRef ref,
    required DateTime selectedDay,
    required List<EventModel> dayEvents,
    required bool showCloseButton,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final displayDate =
        DateTime(selectedDay.year, selectedDay.month, selectedDay.day);
    final dateHeading = DateFormat('EEE, d MMM y').format(displayDate);

    return Column(
      key: const Key('calendar_selected_day_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              Icons.event_note_rounded,
              size: 18,
              color: colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '$dateHeading • ${dayEvents.length} ${dayEvents.length == 1 ? 'Event' : 'Events'}',
                key: const Key('calendar_selected_day_heading'),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (showCloseButton)
              IconButton(
                key: const Key('calendar_clear_selected_day_button'),
                icon: const Icon(Icons.close, size: 18),
                tooltip: 'Close day details',
                visualDensity: VisualDensity.compact,
                onPressed: () => ref
                    .read(calendarSelectedDateProvider.notifier)
                    .selectDate(null),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (dayEvents.isEmpty)
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              child: Text(
                'No events scheduled on $dateHeading.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          for (var i = 0; i < dayEvents.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            EventCard(event: dayEvents[i]),
          ],
      ],
    );
  }
}
