import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/sku_utils.dart';
import '../../../core/utils/url_utils.dart';
import '../../volunteering/state/volunteering_provider.dart';
import '../models/event_model.dart';
import '../state/events_provider.dart';

/// Formats an event start/end ISO date pair for human-readable UK display.
String formatEventDateRange(String start, String end) {
  try {
    final s = DateTime.parse(start);
    final e = DateTime.parse(end);
    final fmt = DateFormat('EEE, d MMM y');
    if (s.year == e.year && s.month == e.month && s.day == e.day) {
      return fmt.format(s);
    }
    return '${DateFormat('d MMM').format(s)} – ${fmt.format(e)}';
  } catch (_) {
    return start;
  }
}

/// Shared tournament card used in both the Events List view and the Calendar
/// selected-day details panel.
class EventCard extends ConsumerWidget {
  final EventModel event;

  const EventCard({
    super.key,
    required this.event,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signupsAsync = ref.watch(eventSignupsProvider(event.sku));
    final progColor = getProgramColor(event.program);
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          await AppRouter.pushEvent(context, event);
          if (context.mounted) {
            final mode = ref.read(eventsViewModeProvider);
            AppRouter.updateBrowserUrl(
              mode == EventsViewMode.calendar
                  ? AppRoutes.calendar
                  : AppRoutes.home,
            );
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top row: Program chip, SKU, and VEX Events link
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: progColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      event.program,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: progColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    event.sku,
                    style: TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  // VEX Events External Link Button
                  IconButton(
                    icon: const Icon(Icons.open_in_new, size: 18),
                    tooltip: 'View on VEX Events (events.vex.com)',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => UrlUtils.openVexEventsPage(event.sku),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Event Name
              Text(
                event.name,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),

              // Date and Location
              Row(
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 14,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      formatEventDateRange(event.startDate, event.endDate),
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    size: 14,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      [event.venue, event.city, event.region]
                          .whereType<String>()
                          .where((s) => s.isNotEmpty)
                          .join(', '),
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 8),

              // Signups summary & Roster CTA
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: signupsAsync.when(
                      data: (signups) {
                        final confirmedCount =
                            signups.where((s) => s.isConfirmed).length;
                        final availableCount =
                            signups.where((s) => s.isAvailable).length;
                        return Row(
                          children: [
                            Icon(
                              Icons.people_outline,
                              size: 16,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '$confirmedCount Confirmed • $availableCount Available',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: confirmedCount > 0
                                      ? AppTheme.statusConfirmed
                                      : colorScheme.onSurfaceVariant,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        );
                      },
                      loading: () => const Text(
                        'Loading volunteers...',
                        style: TextStyle(fontSize: 11),
                        overflow: TextOverflow.ellipsis,
                      ),
                      error: (_, __) => const SizedBox(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'View Roster',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.arrow_forward_ios,
                        size: 12,
                        color: colorScheme.primary,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
