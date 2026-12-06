import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../state/events_provider.dart';
import '../utils/calendar_utils.dart';

DateTime _toLocalCalendarDate(DateTime date) =>
    DateTime(date.year, date.month, date.day);

DateTime _clampLocalDate(
  DateTime value, {
  required DateTime min,
  required DateTime max,
}) {
  if (value.isBefore(min)) return min;
  if (value.isAfter(max)) return max;
  return value;
}

/// Formats an [EventDateFilter] into a concise chip label for the filter bar.
String formatDateFilterChipLabel(EventDateFilter filter, DateTime today) {
  final start = filter.startDate;
  final end = filter.endDate;
  final fullFmt = DateFormat('d MMM y');

  if (start != null && end != null) {
    final localStart = _toLocalCalendarDate(start);
    final localEnd = _toLocalCalendarDate(end);
    if (start == end) {
      return fullFmt.format(localStart);
    }
    if (start.year == end.year) {
      return '${DateFormat('d MMM').format(localStart)} – ${fullFmt.format(localEnd)}';
    }
    return '${fullFmt.format(localStart)} – ${fullFmt.format(localEnd)}';
  }
  if (start != null) {
    return 'From ${fullFmt.format(_toLocalCalendarDate(start))}';
  }
  if (end != null) {
    return 'Until ${fullFmt.format(_toLocalCalendarDate(end))}';
  }
  return 'All dates';
}

/// Opens a responsive dialog allowing volunteers to choose a start date,
/// optional end date, quick presets, or a calendar date range.
Future<EventDateFilter?> showEventDateRangeFilterDialog(
  BuildContext context, {
  required EventDateFilter initialFilter,
  required DateTime today,
}) {
  return showDialog<EventDateFilter>(
    context: context,
    builder: (dialogContext) => _EventDateRangeFilterDialog(
      initialFilter: initialFilter,
      today: normalizeCalendarDate(today),
    ),
  );
}

class _EventDateRangeFilterDialog extends StatefulWidget {
  final EventDateFilter initialFilter;
  final DateTime today;

  const _EventDateRangeFilterDialog({
    required this.initialFilter,
    required this.today,
  });

  @override
  State<_EventDateRangeFilterDialog> createState() =>
      _EventDateRangeFilterDialogState();
}

class _EventDateRangeFilterDialogState
    extends State<_EventDateRangeFilterDialog> {
  late DateTime? _startDate;
  late DateTime? _endDate;

  DateTime get _firstAllowedLocalDate => DateTime(2018, 1, 1);
  DateTime get _lastAllowedLocalDate =>
      DateTime(widget.today.year + 3, 12, 31);

  @override
  void initState() {
    super.initState();
    _startDate = widget.initialFilter.startDate != null
        ? normalizeCalendarDate(widget.initialFilter.startDate!)
        : null;
    _endDate = widget.initialFilter.endDate != null
        ? normalizeCalendarDate(widget.initialFilter.endDate!)
        : null;
  }

  Future<void> _pickStartDate() async {
    final localToday = _toLocalCalendarDate(widget.today);
    final initial = _clampLocalDate(
      _startDate != null ? _toLocalCalendarDate(_startDate!) : localToday,
      min: _firstAllowedLocalDate,
      max: _lastAllowedLocalDate,
    );

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: _firstAllowedLocalDate,
      lastDate: _lastAllowedLocalDate,
      currentDate: localToday,
      helpText: 'Select start date',
    );
    if (picked == null || !mounted) return;

    final normalized = normalizeCalendarDate(picked);
    setState(() {
      _startDate = normalized;
      if (_endDate != null && _endDate!.isBefore(normalized)) {
        _endDate = normalized;
      }
    });
  }

  Future<void> _pickEndDate() async {
    final localToday = _toLocalCalendarDate(widget.today);
    final minLocal = _startDate != null
        ? _clampLocalDate(
            _toLocalCalendarDate(_startDate!),
            min: _firstAllowedLocalDate,
            max: _lastAllowedLocalDate,
          )
        : _firstAllowedLocalDate;
    final initial = _clampLocalDate(
      _endDate != null
          ? _toLocalCalendarDate(_endDate!)
          : (_startDate != null ? _toLocalCalendarDate(_startDate!) : localToday),
      min: minLocal,
      max: _lastAllowedLocalDate,
    );

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: minLocal,
      lastDate: _lastAllowedLocalDate,
      currentDate: localToday,
      helpText: 'Select end date',
    );
    if (picked == null || !mounted) return;

    final normalized = normalizeCalendarDate(picked);
    setState(() {
      _endDate = normalized;
      if (_startDate != null && _startDate!.isAfter(normalized)) {
        _startDate = normalized;
      }
    });
  }

  Future<void> _pickRangeOnCalendar() async {
    final localToday = _toLocalCalendarDate(widget.today);
    DateTimeRange? initialRange;
    if (_startDate != null && _endDate != null) {
      final startLocal = _clampLocalDate(
        _toLocalCalendarDate(_startDate!),
        min: _firstAllowedLocalDate,
        max: _lastAllowedLocalDate,
      );
      final endLocal = _clampLocalDate(
        _toLocalCalendarDate(_endDate!),
        min: startLocal,
        max: _lastAllowedLocalDate,
      );
      initialRange = DateTimeRange(start: startLocal, end: endLocal);
    }

    final pickedRange = await showDateRangePicker(
      context: context,
      firstDate: _firstAllowedLocalDate,
      lastDate: _lastAllowedLocalDate,
      currentDate: localToday,
      initialDateRange: initialRange,
      helpText: 'Select event date range',
      saveText: 'Select',
      builder: (pickerContext, child) {
        if (child == null) return const SizedBox.shrink();
        if (MediaQuery.widthOf(pickerContext) > 400) return child;
        final theme = Theme.of(pickerContext);
        return Theme(
          data: theme.copyWith(
            datePickerTheme: theme.datePickerTheme.copyWith(
              rangePickerHeaderHeadlineStyle: theme.textTheme.titleMedium,
            ),
          ),
          child: child,
        );
      },
    );
    if (pickedRange == null || !mounted) return;

    setState(() {
      _startDate = normalizeCalendarDate(pickedRange.start);
      _endDate = normalizeCalendarDate(pickedRange.end);
    });
  }

  Widget _buildPresetChip({
    required Key key,
    required String label,
    required DateTime? targetStart,
    required DateTime? targetEnd,
  }) {
    final isSelected = _startDate == targetStart && _endDate == targetEnd;
    return ChoiceChip(
      key: key,
      label: Text(label),
      selected: isSelected,
      onSelected: (_) {
        setState(() {
          _startDate = targetStart;
          _endDate = targetEnd;
        });
      },
    );
  }

  Widget _buildDateField({
    required Key fieldKey,
    required Key? clearKey,
    required String label,
    required DateTime? value,
    required String emptyText,
    required VoidCallback onTap,
    required VoidCallback onClear,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final formattedValue = value != null
        ? DateFormat('EEE, d MMM y').format(_toLocalCalendarDate(value))
        : emptyText;

    return Material(
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        key: fieldKey,
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                size: 18,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formattedValue,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight:
                            value != null ? FontWeight.w600 : FontWeight.normal,
                        color: value != null
                            ? colorScheme.onSurface
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (value != null && clearKey != null)
                IconButton(
                  key: clearKey,
                  icon: const Icon(Icons.clear, size: 18),
                  tooltip: 'Clear $label',
                  visualDensity: VisualDensity.compact,
                  onPressed: onClear,
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final next30End = DateTime.utc(
      widget.today.year,
      widget.today.month,
      widget.today.day + 30,
    );
    final yesterday = DateTime.utc(
      widget.today.year,
      widget.today.month,
      widget.today.day - 1,
    );

    return AlertDialog(
      title: Row(
        children: [
          Icon(
            Icons.date_range_outlined,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 8),
          const Expanded(child: Text('Filter by Date')),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _buildPresetChip(
                    key: const Key('date_preset_today_onward'),
                    label: 'Today onward',
                    targetStart: widget.today,
                    targetEnd: null,
                  ),
                  _buildPresetChip(
                    key: const Key('date_preset_all_dates'),
                    label: 'All dates',
                    targetStart: null,
                    targetEnd: null,
                  ),
                  _buildPresetChip(
                    key: const Key('date_preset_next_30_days'),
                    label: 'Next 30 days',
                    targetStart: widget.today,
                    targetEnd: next30End,
                  ),
                  _buildPresetChip(
                    key: const Key('date_preset_past_events'),
                    label: 'Past events',
                    targetStart: null,
                    targetEnd: yesterday,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _buildDateField(
                fieldKey: const Key('date_filter_start_field'),
                clearKey: const Key('date_filter_clear_start_button'),
                label: 'Start date',
                value: _startDate,
                emptyText: 'No start date',
                onTap: _pickStartDate,
                onClear: () => setState(() => _startDate = null),
              ),
              const SizedBox(height: 10),
              _buildDateField(
                fieldKey: const Key('date_filter_end_field'),
                clearKey: const Key('date_filter_clear_end_button'),
                label: 'End date',
                value: _endDate,
                emptyText: 'No end date',
                onTap: _pickEndDate,
                onClear: () => setState(() => _endDate = null),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('date_filter_open_range_picker_button'),
                onPressed: _pickRangeOnCalendar,
                icon: const Icon(Icons.calendar_month_outlined, size: 18),
                label: const Text('Select Range on Calendar'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('date_filter_reset_button'),
          onPressed: () {
            setState(() {
              _startDate = widget.today;
              _endDate = null;
            });
          },
          child: const Text('Reset'),
        ),
        TextButton(
          key: const Key('date_filter_cancel_button'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          key: const Key('date_filter_apply_button'),
          onPressed: () {
            Navigator.of(context).pop(
              EventDateFilter(
                startDate: _startDate,
                endDate: _endDate,
              ),
            );
          },
          child: const Text('Apply'),
        ),
      ],
    );
  }
}
