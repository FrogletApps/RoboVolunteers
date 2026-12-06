import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/routing/app_router.dart';
import '../../admin/screens/admin_portal_screen.dart';
import '../../auth_invites/state/auth_provider.dart';
import '../../events/screens/events_list_screen.dart';
import '../../events/state/events_provider.dart';
import '../../profile/screens/profile_screen.dart';
import '../../settings/screens/settings_screen.dart';

/// Top-level bottom navigation tabs in canonical left-to-right display order.
enum AppNavTab {
  admin,
  events,
  profile,
  settings,
}

extension AppNavTabMetadata on AppNavTab {
  String get routePath {
    switch (this) {
      case AppNavTab.admin:
        return AppRoutes.admin;
      case AppNavTab.events:
        return AppRoutes.home;
      case AppNavTab.profile:
        return AppRoutes.profile;
      case AppNavTab.settings:
        return AppRoutes.settings;
    }
  }

  String get appBarTitle {
    switch (this) {
      case AppNavTab.admin:
        return 'Admin Portal';
      case AppNavTab.events:
        return 'RoboVolunteers';
      case AppNavTab.profile:
        return 'Volunteer Profile';
      case AppNavTab.settings:
        return 'Settings';
    }
  }

  String get navLabel {
    switch (this) {
      case AppNavTab.admin:
        return 'Admin';
      case AppNavTab.events:
        return 'Events';
      case AppNavTab.profile:
        return 'Profile';
      case AppNavTab.settings:
        return 'Settings';
    }
  }

  Key get destinationKey {
    switch (this) {
      case AppNavTab.admin:
        return const Key('nav_destination_admin');
      case AppNavTab.events:
        return const Key('nav_destination_events');
      case AppNavTab.profile:
        return const Key('nav_destination_profile');
      case AppNavTab.settings:
        return const Key('nav_destination_settings');
    }
  }

  IconData get icon {
    switch (this) {
      case AppNavTab.admin:
        return Icons.admin_panel_settings_outlined;
      case AppNavTab.events:
        return Icons.event_outlined;
      case AppNavTab.profile:
        return Icons.person_outline;
      case AppNavTab.settings:
        return Icons.settings_outlined;
    }
  }

  IconData get selectedIcon {
    switch (this) {
      case AppNavTab.admin:
        return Icons.admin_panel_settings;
      case AppNavTab.events:
        return Icons.event;
      case AppNavTab.profile:
        return Icons.person;
      case AppNavTab.settings:
        return Icons.settings;
    }
  }
}

/// Primary authenticated application shell with RoboRef-style Material 3
/// bottom [NavigationBar] (Admin, Events, Profile, Settings).
class MainNavigationScreen extends ConsumerStatefulWidget {
  final AppNavTab initialTab;
  final EventsViewMode? initialEventsViewMode;

  const MainNavigationScreen({
    super.key,
    this.initialTab = AppNavTab.events,
    this.initialEventsViewMode,
  });

  @override
  ConsumerState<MainNavigationScreen> createState() =>
      _MainNavigationScreenState();
}

class _MainNavigationScreenState extends ConsumerState<MainNavigationScreen> {
  late AppNavTab _selectedTab;
  late final Set<AppNavTab> _visitedTabs;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab;
    _visitedTabs = {widget.initialTab};
  }

  void _selectTab(AppNavTab tab) {
    if (_selectedTab == tab) return;
    setState(() {
      _selectedTab = tab;
      _visitedTabs.add(tab);
    });
    final routePath = tab == AppNavTab.events &&
            ref.read(eventsViewModeProvider) == EventsViewMode.calendar
        ? AppRoutes.calendar
        : tab.routePath;
    AppRouter.updateBrowserUrl(routePath);
  }

  Widget _buildTabScreen(AppNavTab tab) {
    switch (tab) {
      case AppNavTab.admin:
        return const AdminPortalScreen(showAppBar: false);
      case AppNavTab.events:
        return EventsListScreen(
          showAppBar: false,
          initialViewMode: widget.initialEventsViewMode,
        );
      case AppNavTab.profile:
        return const ProfileScreen(showAppBar: false);
      case AppNavTab.settings:
        return const SettingsScreen(showAppBar: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(isAdminProvider);

    // If a non-admin navigates directly to /admin, show the access-denied screen
    // with a clean path back to Events instead of showing an Admin nav tab.
    if (!isAdmin && _selectedTab == AppNavTab.admin) {
      return AdminPortalScreen(
        showAppBar: true,
        onBackToEvents: () => _selectTab(AppNavTab.events),
      );
    }

    final visibleTabs = <AppNavTab>[
      if (isAdmin) AppNavTab.admin,
      AppNavTab.events,
      AppNavTab.profile,
      AppNavTab.settings,
    ];

    final currentIndex = visibleTabs.indexOf(_selectedTab);
    final safeIndex =
        currentIndex >= 0 ? currentIndex : visibleTabs.indexOf(AppNavTab.events);
    final activeTab = visibleTabs[safeIndex];
    _visitedTabs.add(activeTab);

    return Scaffold(
      appBar: AppBar(
        title: Text(activeTab.appBarTitle),
      ),
      body: IndexedStack(
        index: safeIndex,
        children: [
          for (final tab in visibleTabs)
            _visitedTabs.contains(tab)
                ? _buildTabScreen(tab)
                : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        key: const Key('main_bottom_navigation_bar'),
        selectedIndex: safeIndex,
        onDestinationSelected: (idx) => _selectTab(visibleTabs[idx]),
        destinations: [
          for (final tab in visibleTabs)
            NavigationDestination(
              key: tab.destinationKey,
              icon: Icon(tab.icon),
              selectedIcon: Icon(tab.selectedIcon),
              label: tab.navLabel,
            ),
        ],
      ),
    );
  }
}
