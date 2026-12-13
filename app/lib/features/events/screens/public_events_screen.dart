import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/routing/app_router.dart';
import '../state/events_provider.dart';
import 'events_list_screen.dart';

/// Public (non-logged-in) view allowing anyone to browse VEX events and export
/// individual `.ics` calendar files without exposing volunteer details or
/// event attendance information.
class PublicEventsScreen extends ConsumerWidget {
  final EventsViewMode? initialEventsViewMode;

  const PublicEventsScreen({
    super.key,
    this.initialEventsViewMode,
  });

  Future<void> _openLogin(BuildContext context, WidgetRef ref) async {
    await AppRouter.push(context, AppRoutes.login);
    if (context.mounted) {
      final mode = ref.read(eventsViewModeProvider);
      AppRouter.updateBrowserUrl(
        mode == EventsViewMode.calendar ? AppRoutes.calendar : AppRoutes.home,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: const Text('RoboVolunteers'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              key: const Key('public_login_button'),
              onPressed: () => _openLogin(context, ref),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: Colors.white.withValues(alpha: 0.16),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              icon: const Icon(Icons.login_rounded, size: 18),
              label: const Text(
                'Sign In',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
      body: EventsListScreen(
        showAppBar: false,
        initialViewMode: initialEventsViewMode,
      ),
    );
  }
}
