import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/sku_utils.dart';
import '../../../core/utils/url_utils.dart';
import '../../auth_invites/state/auth_provider.dart';
import '../../volunteering/models/signup_model.dart';
import '../../volunteering/state/volunteering_provider.dart';
import '../models/event_model.dart';
import '../services/ical_export_service.dart';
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

  EventSignupModel? _resolveUserSignup(
    WidgetRef ref,
    AsyncValue<List<EventSignupModel>> signupsAsync,
  ) {
    final cleanSku = event.sku.trim().toUpperCase();
    final mySignups = ref.read(myVolunteerSignupsProvider).asData?.value;
    if (mySignups != null && cleanSku.isNotEmpty) {
      for (final signup in mySignups) {
        if (signup.sku.trim().toUpperCase() == cleanSku) {
          return signup;
        }
      }
    }

    final currentUserId = ref.read(currentVolunteerProvider)?.id;
    final eventSignups = signupsAsync.asData?.value;
    if (currentUserId != null && eventSignups != null) {
      for (final signup in eventSignups) {
        if (signup.volunteerId == currentUserId) {
          return signup;
        }
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAuthenticated = ref.watch(isAuthenticatedProvider);
    final signupsAsync = isAuthenticated
        ? ref.watch(eventSignupsProvider(event.sku))
        : null;
    final progColor = getProgramColor(event.program);
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: isAuthenticated
            ? () async {
                await AppRouter.pushEvent(context, event);
                if (context.mounted) {
                  final mode = ref.read(eventsViewModeProvider);
                  AppRouter.updateBrowserUrl(
                    mode == EventsViewMode.calendar
                        ? AppRoutes.calendar
                        : AppRoutes.home,
                  );
                }
              }
            : null,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top row: Program chip, SKU, and (when authenticated) quick action icons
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
                  Expanded(
                    child: Text(
                      event.sku,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (isAuthenticated && signupsAsync != null) ...[
                    // Export to Calendar (.ics) Button
                    IconButton(
                      key: Key('event_card_export_ical_${event.sku}'),
                      icon: const Icon(Icons.file_download_outlined, size: 18),
                      tooltip: 'Export to calendar (.ics)',
                      visualDensity: VisualDensity.compact,
                      onPressed: () async {
                        final userSignup =
                            _resolveUserSignup(ref, signupsAsync);
                        final result = await ref
                            .read(icalExportServiceProvider)
                            .exportEvent(event, userSignup: userSignup);
                        if (!context.mounted) return;
                        await showIcalExportFeedback(context, result);
                      },
                    ),
                    // VEX Events External Link Button
                    IconButton(
                      icon: const Icon(Icons.open_in_new, size: 18),
                      tooltip: 'View on VEX Events (events.vex.com)',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => UrlUtils.openVexEventsPage(event.sku),
                    ),
                  ],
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

              // Footer: Volunteer roster summary (authenticated) OR public event actions (guest)
              if (isAuthenticated && signupsAsync != null)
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
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      TextButton.icon(
                        key: Key('event_card_export_ical_${event.sku}'),
                        onPressed: () async {
                          final result = await ref
                              .read(icalExportServiceProvider)
                              .exportEvent(event);
                          if (!context.mounted) return;
                          await showIcalExportFeedback(context, result);
                        },
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                        ),
                        icon: const Icon(Icons.file_download_outlined, size: 18),
                        label: const Text(
                          'Export .ics',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        key: Key('event_card_vex_link_${event.sku}'),
                        onPressed: () => UrlUtils.openVexEventsPage(event.sku),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                        ),
                        icon: const Icon(Icons.open_in_new, size: 16),
                        label: const Text(
                          'VEX Events',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
