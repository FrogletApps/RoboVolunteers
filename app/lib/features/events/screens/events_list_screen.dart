import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth_invites/state/auth_provider.dart';
import '../../volunteering/models/signup_model.dart';
import '../../volunteering/state/volunteering_provider.dart';
import '../models/event_model.dart';
import '../services/ical_export_service.dart';
import '../state/events_provider.dart';
import '../utils/calendar_utils.dart';
import '../utils/ical_utils.dart';
import '../widgets/event_card.dart';
import '../widgets/event_date_range_picker_dialog.dart';
import '../widgets/events_calendar_view.dart';

enum _EventsExportScope {
  myEvents,
  myConfirmed,
  shownEvents,
}

class EventsListScreen extends ConsumerStatefulWidget {
  final bool showAppBar;
  final EventsViewMode? initialViewMode;

  const EventsListScreen({
    super.key,
    this.showAppBar = true,
    this.initialViewMode,
  });

  /// Width threshold below which the three filter groups stack onto three separate lines
  static const double kCompactFilterBreakpoint = 780;

  /// Width threshold below which the List / Calendar toggle stacks underneath Search
  static const double kCompactSearchRowBreakpoint = 560;

  static String formatDateRange(String start, String end) =>
      formatEventDateRange(start, end);

  @override
  ConsumerState<EventsListScreen> createState() => _EventsListScreenState();
}

class _EventsListScreenState extends ConsumerState<EventsListScreen> {
  late final TextEditingController _searchController;
  bool _initialModeApplied = false;
  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    _searchController =
        TextEditingController(text: ref.read(eventSearchQueryProvider));
    if (widget.initialViewMode != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref
            .read(eventsViewModeProvider.notifier)
            .setMode(widget.initialViewMode!);
        setState(() {
          _initialModeApplied = true;
        });
      });
    } else {
      _initialModeApplied = true;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Color _getSignupFilterColor(String option) {
    if (option == kConfirmedFilter) return AppTheme.statusConfirmed;
    if (option == kAvailableFilter) return AppTheme.statusAvailable;
    return AppTheme.brandGreen;
  }

  Widget _buildSearchField(String searchQuery) {
    return TextField(
      controller: _searchController,
      decoration: InputDecoration(
        hintText: 'Search tournaments, cities, or SKUs...',
        prefixIcon: const Icon(Icons.search, size: 20),
        suffixIcon: searchQuery.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.clear, size: 18),
                onPressed: () =>
                    ref.read(eventSearchQueryProvider.notifier).setQuery(''),
              )
            : null,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      onChanged: (val) {
        ref.read(eventSearchQueryProvider.notifier).setQuery(val);
      },
    );
  }

  Widget _buildExportMenuButton(
    BuildContext context, {
    required List<EventModel> shownEvents,
    required bool hasActiveFilters,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final foregroundColor =
        _isExporting ? colorScheme.onSurfaceVariant : colorScheme.primary;

    return PopupMenuButton<_EventsExportScope>(
      key: const Key('events_export_ical_button'),
      tooltip: 'Export calendar (.ics)',
      enabled: !_isExporting,
      onSelected: (scope) =>
          _handleBulkExport(scope, shownEvents, hasActiveFilters),
      itemBuilder: (menuContext) => [
        const PopupMenuItem<_EventsExportScope>(
          key: Key('export_ical_my_events'),
          value: _EventsExportScope.myEvents,
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.event_note_outlined),
            title: Text('My Events'),
            subtitle: Text('All events you are signed up for (.ics)'),
          ),
        ),
        const PopupMenuItem<_EventsExportScope>(
          key: Key('export_ical_my_confirmed'),
          value: _EventsExportScope.myConfirmed,
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.check_circle_outline),
            title: Text('My Confirmed Events'),
            subtitle: Text('Only Confirmed signups (.ics)'),
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<_EventsExportScope>(
          key: const Key('export_ical_shown_events'),
          value: _EventsExportScope.shownEvents,
          enabled: shownEvents.isNotEmpty,
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_month_outlined),
            title: Text(
              hasActiveFilters
                  ? 'Filtered Events (${shownEvents.length})'
                  : 'All Shown Events (${shownEvents.length})',
            ),
            subtitle: const Text('Currently displayed events (.ics)'),
          ),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: colorScheme.outline.withValues(alpha: 0.7),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_isExporting)
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: foregroundColor,
                ),
              )
            else
              Icon(
                Icons.file_download_outlined,
                size: 16,
                color: foregroundColor,
              ),
            const SizedBox(width: 5),
            Text(
              'Export',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: foregroundColor,
              ),
            ),
            Icon(
              Icons.arrow_drop_down,
              size: 18,
              color: foregroundColor,
            ),
          ],
        ),
      ),
    );
  }

  void _showExportMessage(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _handleBulkExport(
    _EventsExportScope scope,
    List<EventModel> shownEvents,
    bool hasActiveFilters,
  ) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    try {
      final exportService = ref.read(icalExportServiceProvider);

      if (scope == _EventsExportScope.shownEvents) {
        if (shownEvents.isEmpty) {
          _showExportMessage('No events available to export.');
          return;
        }
        final cachedSignups =
            ref.read(myVolunteerSignupsProvider).asData?.value ??
                const <EventSignupModel>[];
        final signupsBySku = <String, EventSignupModel>{
          for (final signup in cachedSignups)
            if (signup.sku.trim().isNotEmpty)
              signup.sku.trim().toUpperCase(): signup,
        };
        final result = await exportService.exportEvents(
          events: shownEvents,
          userSignupsBySku: signupsBySku,
          fileName: buildEventsIcalFileName('events'),
          calendarName: hasActiveFilters
              ? 'RoboVolunteers - Filtered Events'
              : 'RoboVolunteers Events',
        );
        if (!mounted) return;
        await showIcalExportFeedback(context, result);
        return;
      }

      final mySignups = await ref.read(myVolunteerSignupsProvider.future);
      final relevantSignups = scope == _EventsExportScope.myConfirmed
          ? mySignups.where((s) => s.isConfirmed).toList()
          : mySignups;

      if (relevantSignups.isEmpty) {
        if (!mounted) return;
        _showExportMessage(
          scope == _EventsExportScope.myConfirmed
              ? 'You have no confirmed events to export.'
              : 'You are not signed up for any events yet.',
        );
        return;
      }

      final signupsBySku = <String, EventSignupModel>{
        for (final signup in relevantSignups)
          if (signup.sku.trim().isNotEmpty)
            signup.sku.trim().toUpperCase(): signup,
      };
      if (signupsBySku.isEmpty) {
        if (!mounted) return;
        _showExportMessage('No valid event SKUs found for your signups.');
        return;
      }

      final shownBySku = <String, EventModel>{
        for (final event in shownEvents)
          if (event.sku.trim().isNotEmpty)
            event.sku.trim().toUpperCase(): event,
      };
      final missingSkus = signupsBySku.keys
          .where((sku) => !shownBySku.containsKey(sku))
          .toSet();
      final exportList = <EventModel>[
        for (final sku in signupsBySku.keys)
          if (shownBySku.containsKey(sku)) shownBySku[sku]!,
      ];

      if (missingSkus.isNotEmpty) {
        final fetched = await ref
            .read(vexEventsServiceProvider)
            .searchEventsBySkus(skus: missingSkus);
        exportList.addAll(fetched);
      }

      final result = await exportService.exportEvents(
        events: exportList,
        userSignupsBySku: signupsBySku,
        fileName: buildEventsIcalFileName(
          scope == _EventsExportScope.myConfirmed
              ? 'confirmed-events'
              : 'my-events',
        ),
        calendarName: scope == _EventsExportScope.myConfirmed
            ? 'RoboVolunteers - Confirmed Events'
            : 'RoboVolunteers - My Events',
      );
      if (!mounted) return;
      await showIcalExportFeedback(
        context,
        result,
        emptyMessage: 'No matching events found to export.',
      );
    } catch (_) {
      if (!mounted) return;
      _showExportMessage(
        'Unable to load your events for export. Please try again.',
      );
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  Widget _buildViewModeSelector(EventsViewMode activeViewMode) {
    return SegmentedButton<EventsViewMode>(
      key: const Key('events_view_mode_selector'),
      showSelectedIcon: false,
      style: const ButtonStyle(
        visualDensity: VisualDensity.compact,
      ),
      segments: const [
        ButtonSegment<EventsViewMode>(
          value: EventsViewMode.list,
          icon: Icon(Icons.view_list_rounded, size: 18),
          label: Text('List'),
        ),
        ButtonSegment<EventsViewMode>(
          value: EventsViewMode.calendar,
          icon: Icon(Icons.calendar_month_rounded, size: 18),
          label: Text('Calendar'),
        ),
      ],
      selected: {activeViewMode},
      onSelectionChanged: (selection) {
        final nextMode = selection.first;
        if (!_initialModeApplied) {
          setState(() {
            _initialModeApplied = true;
          });
        }
        ref.read(eventsViewModeProvider.notifier).setMode(nextMode);
        AppRouter.updateBrowserUrl(
          nextMode == EventsViewMode.calendar
              ? AppRoutes.calendar
              : AppRoutes.home,
        );
      },
    );
  }

  List<Widget> _buildEventTypeChips(String selectedProgram) {
    return [
      for (var i = 0; i < kEventTypeFilterOptions.length; i++)
        Padding(
          padding: EdgeInsets.only(
            right: i < kEventTypeFilterOptions.length - 1 ? 6 : 0,
          ),
          child: Builder(
            builder: (context) {
              final prog = kEventTypeFilterOptions[i];
              final isSelected = selectedProgram == prog;
              return FilterChip(
                label: Text(prog),
                selected: isSelected,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                selectedColor: AppTheme.brandGreen.withValues(alpha: 0.15),
                checkmarkColor: AppTheme.brandGreen,
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? AppTheme.brandGreen : null,
                ),
                onSelected: (val) {
                  ref
                      .read(selectedProgramFilterProvider.notifier)
                      .setProgram(val ? prog : 'All');
                },
              );
            },
          ),
        ),
    ];
  }

  List<Widget> _buildSignupStatusChips(String? selectedSignupFilter) {
    return [
      for (var i = 0; i < kSignupStatusFilterOptions.length; i++)
        Padding(
          padding: EdgeInsets.only(
            right: i < kSignupStatusFilterOptions.length - 1 ? 6 : 0,
          ),
          child: Builder(
            builder: (context) {
              final option = kSignupStatusFilterOptions[i];
              final isSelected = selectedSignupFilter == option;
              final accent = _getSignupFilterColor(option);
              return FilterChip(
                label: Text(option),
                selected: isSelected,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                selectedColor: accent.withValues(alpha: 0.15),
                checkmarkColor: accent,
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? accent : null,
                ),
                onSelected: (val) {
                  ref
                      .read(selectedSignupFilterProvider.notifier)
                      .setFilter(val ? option : null);
                },
              );
            },
          ),
        ),
    ];
  }

  Widget _buildDateFilterChip(
    BuildContext context, {
    required EventDateFilter dateFilter,
    required DateTime today,
    required bool isCustomDateFilter,
  }) {
    final label = formatDateFilterChipLabel(dateFilter, today);
    return ActionChip(
      key: const Key('event_date_filter_button'),
      tooltip: 'Filter by date range',
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      avatar: Icon(
        Icons.date_range_outlined,
        size: 16,
        color: isCustomDateFilter ? AppTheme.brandGreen : null,
      ),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: isCustomDateFilter ? FontWeight.bold : FontWeight.normal,
          color: isCustomDateFilter ? AppTheme.brandGreen : null,
        ),
      ),
      backgroundColor: isCustomDateFilter
          ? AppTheme.brandGreen.withValues(alpha: 0.15)
          : null,
      onPressed: () async {
        final result = await showEventDateRangeFilterDialog(
          context,
          initialFilter: dateFilter,
          today: today,
        );
        if (result == null || !mounted) return;
        ref.read(eventDateFilterProvider.notifier).setDateRange(
              startDate: result.startDate,
              endDate: result.endDate,
            );
      },
    );
  }

  Widget _buildClearButton(bool hasActiveFilters) {
    final activeColor = Colors.red.shade700;
    final idleColor = Colors.grey[600];
    return TextButton.icon(
      key: const Key('clear_filters_button'),
      onPressed: () {
        clearAllEventFilters(ref);
      },
      icon: Icon(
        Icons.filter_alt_off_outlined,
        size: 16,
        color: hasActiveFilters ? activeColor : idleColor,
      ),
      label: Text(
        'Clear',
        style: TextStyle(
          fontSize: 12,
          fontWeight: hasActiveFilters ? FontWeight.bold : FontWeight.w500,
          color: hasActiveFilters ? activeColor : idleColor,
        ),
      ),
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
    );
  }

  ({String title, String subtitle}) _resolveEmptyStateCopy({
    required String searchQuery,
    required String selectedProgram,
    required String? selectedSignupFilter,
    required EventDateFilter dateFilter,
    required DateTime today,
  }) {
    final hasSearchQuery = searchQuery.trim().isNotEmpty;
    final isAllPrograms = selectedProgram == 'All';
    final isDefaultDateFilter = dateFilter.isDefaultFor(today);
    var emptyTitle = 'No events match your filters.';
    var emptySubtitle =
        'Tap Clear to reset filters or search with another keyword.';

    if (!hasSearchQuery && isAllPrograms && selectedSignupFilter != null) {
      if (isDefaultDateFilter) {
        if (selectedSignupFilter == kConfirmedFilter) {
          emptyTitle = 'You have no confirmed events yet.';
          emptySubtitle =
              'Confirm your attendance on an event or tap Clear to view all events.';
        } else if (selectedSignupFilter == kAvailableFilter) {
          emptyTitle = 'You have no events marked as Available.';
          emptySubtitle =
              'Mark yourself as Available on an event or tap Clear to view all events.';
        } else {
          emptyTitle = 'You are not signed up for any events yet.';
          emptySubtitle =
              'Select an event to register as Available or Confirmed, or tap Clear to view all events.';
        }
      } else {
        emptyTitle = 'No matching signups in this date range.';
        emptySubtitle =
            'Adjust the date filter or tap Clear to reset filters.';
      }
    } else if (!hasSearchQuery &&
        isAllPrograms &&
        selectedSignupFilter == null) {
      if (isDefaultDateFilter) {
        emptyTitle = 'No upcoming events found.';
        emptySubtitle =
            'Adjust the date filter to view older events or check back later.';
      } else {
        emptyTitle = 'No events match your date range.';
        emptySubtitle =
            'Adjust the date filter or tap Clear to reset filters.';
      }
    }

    return (title: emptyTitle, subtitle: emptySubtitle);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String>(eventSearchQueryProvider, (_, next) {
      if (_searchController.text != next) {
        _searchController.text = next;
      }
    });

    final isAuthenticated = ref.watch(isAuthenticatedProvider);
    final eventsAsync = ref.watch(ukEventsListProvider);
    final selectedProgram = ref.watch(selectedProgramFilterProvider);
    final selectedSignupFilter =
        isAuthenticated ? ref.watch(selectedSignupFilterProvider) : null;
    final searchQuery = ref.watch(eventSearchQueryProvider);
    final dateFilter = ref.watch(eventDateFilterProvider);
    final today = normalizeCalendarDate(ref.watch(calendarClockProvider)());
    final providerViewMode = ref.watch(eventsViewModeProvider);

    final activeViewMode =
        (!_initialModeApplied && widget.initialViewMode != null)
            ? widget.initialViewMode!
            : providerViewMode;

    final isCustomDateFilter = !dateFilter.isDefaultFor(today);
    final hasActiveFilters = selectedProgram != 'All' ||
        selectedSignupFilter != null ||
        searchQuery.trim().isNotEmpty ||
        isCustomDateFilter;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headerBorderColor =
        isDark ? const Color(0xFF334155) : Colors.grey.shade200;
    final dividerColor =
        isDark ? const Color(0xFF334155) : Colors.grey.shade300;

    return Scaffold(
      appBar: widget.showAppBar
          ? AppBar(
              title: const Text('RoboVolunteers'),
            )
          : null,
      body: Column(
        children: [
          // Search, View Mode Switcher & Filters Header
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              border: Border(bottom: BorderSide(color: headerBorderColor)),
            ),
            child: Column(
              children: [
                LayoutBuilder(
                  builder: (context, searchRowConstraints) {
                    final searchField = _buildSearchField(searchQuery);
                    final viewSelector = _buildViewModeSelector(activeViewMode);
                    final exportButton = isAuthenticated
                        ? _buildExportMenuButton(
                            context,
                            shownEvents: eventsAsync.asData?.value ?? const [],
                            hasActiveFilters: hasActiveFilters,
                          )
                        : null;

                    if (searchRowConstraints.maxWidth <
                        EventsListScreen.kCompactSearchRowBreakpoint) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          searchField,
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(child: viewSelector),
                              if (exportButton != null) ...[
                                const SizedBox(width: 8),
                                exportButton,
                              ],
                            ],
                          ),
                        ],
                      );
                    }

                    return Row(
                      children: [
                        Expanded(child: searchField),
                        const SizedBox(width: 12),
                        viewSelector,
                        if (exportButton != null) ...[
                          const SizedBox(width: 8),
                          exportButton,
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 10),
                // Responsive Event Filter Groups (1 horizontal row when wide; 3 separate lines when narrow)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final eventTypeChips =
                        _buildEventTypeChips(selectedProgram);
                    final signupStatusChips =
                        _buildSignupStatusChips(selectedSignupFilter);
                    final dateFilterChip = _buildDateFilterChip(
                      context,
                      dateFilter: dateFilter,
                      today: today,
                      isCustomDateFilter: isCustomDateFilter,
                    );
                    final clearButton = _buildClearButton(hasActiveFilters);

                    if (constraints.maxWidth <
                        EventsListScreen.kCompactFilterBreakpoint) {
                      return Column(
                        key: const Key('filters_three_line_layout'),
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Center(
                            key: const Key('filter_group_event_types'),
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: eventTypeChips,
                              ),
                            ),
                          ),
                          Divider(
                            key: const Key(
                                'event_filters_horizontal_divider_1'),
                            height: 16,
                            thickness: 1,
                            color: dividerColor,
                          ),
                          if (isAuthenticated) ...[
                            Center(
                              key: const Key('filter_group_signup_status'),
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: signupStatusChips,
                                ),
                              ),
                            ),
                            Divider(
                              key: const Key(
                                  'event_filters_horizontal_divider_2'),
                              height: 14,
                              thickness: 1,
                              color: dividerColor,
                            ),
                          ],
                          Center(
                            key: const Key('filter_group_date_range'),
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [dateFilterChip],
                              ),
                            ),
                          ),
                          Divider(
                            key: const Key(
                                'event_filters_horizontal_divider_3'),
                            height: 14,
                            thickness: 1,
                            color: dividerColor,
                          ),
                          Center(
                            key: const Key('filter_group_clear'),
                            child: clearButton,
                          ),
                        ],
                      );
                    }

                    return Row(
                      key: const Key('filters_single_line_layout'),
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  key: const Key('filter_group_event_types'),
                                  mainAxisSize: MainAxisSize.min,
                                  children: eventTypeChips,
                                ),
                                Container(
                                  key: const Key(
                                      'event_filters_vertical_divider'),
                                  width: 1,
                                  height: 24,
                                  margin: const EdgeInsets.symmetric(
                                      horizontal: 10),
                                  color: dividerColor,
                                ),
                                if (isAuthenticated) ...[
                                  Row(
                                    key:
                                        const Key('filter_group_signup_status'),
                                    mainAxisSize: MainAxisSize.min,
                                    children: signupStatusChips,
                                  ),
                                  Container(
                                    key: const Key(
                                        'event_filters_vertical_divider_2'),
                                    width: 1,
                                    height: 24,
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 10),
                                    color: dividerColor,
                                  ),
                                ],
                                KeyedSubtree(
                                  key: const Key('filter_group_date_range'),
                                  child: dateFilterChip,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        KeyedSubtree(
                          key: const Key('filter_group_clear'),
                          child: clearButton,
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),

          // Events List or Calendar View
          Expanded(
            child: eventsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline,
                          size: 48, color: Colors.red),
                      const SizedBox(height: 12),
                      Text(
                        'Error loading events: $err',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: () {
                          if (selectedSignupFilter != null) {
                            ref.invalidate(myVolunteerSignupsProvider);
                          }
                          return ref.refresh(ukEventsListProvider);
                        },
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (events) {
                Future<void> refreshEvents() {
                  if (selectedSignupFilter != null) {
                    ref.invalidate(myVolunteerSignupsProvider);
                  }
                  return ref.refresh(ukEventsListProvider.future);
                }

                final emptyCopy = _resolveEmptyStateCopy(
                  searchQuery: searchQuery,
                  selectedProgram: selectedProgram,
                  selectedSignupFilter: selectedSignupFilter,
                  dateFilter: dateFilter,
                  today: today,
                );

                if (activeViewMode == EventsViewMode.calendar) {
                  return EventsCalendarView(
                    events: events,
                    emptyTitle: emptyCopy.title,
                    emptySubtitle: emptyCopy.subtitle,
                    onRefresh: refreshEvents,
                  );
                }

                if (events.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.event_busy,
                              size: 48, color: Colors.grey[400]),
                          const SizedBox(height: 12),
                          Text(
                            emptyCopy.title,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.bold),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            emptyCopy.subtitle,
                            style: TextStyle(
                                fontSize: 13, color: Colors.grey[600]),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: refreshEvents,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    itemCount: events.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final event = events[index];
                      return EventCard(event: event);
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
