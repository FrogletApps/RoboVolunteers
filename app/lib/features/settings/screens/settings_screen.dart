import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/utils/app_environment.dart';
import '../../../core/utils/debug_info_formatter.dart';
import '../../../core/utils/url_utils.dart';
import '../../auth_invites/state/auth_provider.dart';
import '../../events/state/events_provider.dart';
import '../state/server_info_provider.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  final bool showAppBar;
  final Future<bool> Function(String url)? onOpenUrl;
  final Future<bool> Function(String email)? onOpenEmail;
  final String? overrideVersion;

  const SettingsScreen({
    super.key,
    this.showAppBar = true,
    this.onOpenUrl,
    this.onOpenEmail,
    this.overrideVersion,
  });

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  String _version = '2026.12.6+60';

  @override
  void initState() {
    super.initState();
    if (widget.overrideVersion != null) {
      _version = widget.overrideVersion!;
    } else {
      _loadAppVersion();
    }
    Future.microtask(() {
      if (!mounted) return;
      final info = ref.read(serverInfoProvider);
      if (info.status == ServerInfoStatus.checking &&
          info.serverVersion == null) {
        ref.read(serverInfoProvider.notifier).fetchServerInfo();
      }
    });
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        if (info.buildNumber.isNotEmpty) {
          _version = '${info.version}+${info.buildNumber}';
        } else if (info.version.isNotEmpty) {
          _version = info.version;
        }
      });
    } catch (_) {
      // Fallback to default version if platform channel is unavailable (e.g. tests)
    }
  }

  Future<bool> _launchUrl(String url) {
    if (widget.onOpenUrl != null) {
      return widget.onOpenUrl!(url);
    }
    return UrlUtils.openExternalUrl(url);
  }

  Future<bool> _launchEmail(String email) {
    if (widget.onOpenEmail != null) {
      return widget.onOpenEmail!(email);
    }
    return UrlUtils.openEmail(recipientEmail: email);
  }

  Future<void> _openLink(
    BuildContext context, {
    required Future<bool> Function() launcher,
    required String displayTarget,
  }) async {
    final launched = await launcher();
    if (!launched && context.mounted) {
      await Clipboard.setData(ClipboardData(text: displayTarget));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not open link. Copied to clipboard: $displayTarget'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showContactUsDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final dialogColorScheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: Row(
            children: [
              Icon(
                Icons.mail_outline_rounded,
                color: dialogColorScheme.primary,
                size: 22,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Contact Us',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "If you've got feedback about RoboVolunteers feel free to get in touch!",
                  style: TextStyle(fontSize: 14, height: 1.4),
                ),
                const SizedBox(height: 16),
                Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    leading: Icon(
                      Icons.email_outlined,
                      color: dialogColorScheme.primary,
                    ),
                    title: const Text(
                      UrlUtils.contactEmail,
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    trailing: const Icon(Icons.open_in_new, size: 18),
                    onTap: () => _openLink(
                      context,
                      launcher: () => _launchEmail(UrlUtils.contactEmail),
                      displayTarget: UrlUtils.contactEmail,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    leading: Icon(
                      Icons.bug_report_outlined,
                      color: dialogColorScheme.primary,
                    ),
                    title: const Text(
                      'RoboVolunteers GitHub Issues',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    subtitle: const Text(
                      UrlUtils.githubIssuesUrl,
                      style: TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.open_in_new, size: 18),
                    onTap: () => _openLink(
                      context,
                      launcher: () => _launchUrl(UrlUtils.githubIssuesUrl),
                      displayTarget: UrlUtils.githubIssuesUrl,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _confirmAndLogout(BuildContext context, WidgetRef ref) async {
    final navigator = Navigator.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log Out?'),
        content: const Text(
          'Are you sure you want to log out of RoboVolunteers?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Log Out'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      clearAllEventFilters(ref);
      ref.read(eventsViewModeProvider.notifier).setMode(EventsViewMode.list);
      ref.read(calendarSelectedDateProvider.notifier).selectDate(null);
      await ref.read(authControllerProvider.notifier).logout();
      AppRouter.updateBrowserUrl(AppRoutes.home);
      if (navigator.mounted) {
        navigator.popUntil((route) => route.isFirst);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final user = ref.watch(currentVolunteerProvider);
    final isAdmin = ref.watch(isAdminProvider);
    final serverInfo = ref.watch(serverInfoProvider);
    final appEnv = ref.watch(appEnvironmentProvider) ?? getAppEnvironment();
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: widget.showAppBar
          ? AppBar(
              title: const Text('Settings'),
            )
          : null,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Appearance Section (matches RoboRef Settings)
                const Text(
                  'Appearance',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  'Choose how RoboVolunteers looks on your device.',
                  style: TextStyle(
                    fontSize: 13,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    key: const Key('theme_mode_selector'),
                    segments: const [
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.system,
                        label: Text('Device'),
                        icon: Icon(Icons.brightness_auto),
                      ),
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.light,
                        label: Text('Light'),
                        icon: Icon(Icons.light_mode_outlined),
                      ),
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.dark,
                        label: Text('Dark'),
                        icon: Icon(Icons.dark_mode_outlined),
                      ),
                    ],
                    selected: {themeMode},
                    onSelectionChanged: (newSelection) {
                      ref
                          .read(themeModeProvider.notifier)
                          .setThemeMode(newSelection.first);
                    },
                  ),
                ),
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 24),

                // Account & Log Out Section
                const Text(
                  'Account',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (user != null) ...[
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 22,
                                backgroundColor: AppTheme.brandGreen,
                                child: Text(
                                  user.name.isNotEmpty
                                      ? user.name[0].toUpperCase()
                                      : 'V',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            user.name,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.bold,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (isAdmin) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppTheme.epVerifiedGold
                                                  .withValues(alpha: 0.16),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: const Text(
                                              'Admin',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: AppTheme.epVerifiedGold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      user.email,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          const Divider(height: 1),
                          const SizedBox(height: 16),
                        ],
                        OutlinedButton.icon(
                          key: const Key('logout_button'),
                          onPressed: () => _confirmAndLogout(context, ref),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red.shade700,
                            side: BorderSide(color: Colors.red.shade400),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                          ),
                          icon: const Icon(Icons.logout),
                          label: const Text(
                            'Log Out',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 24),

                // About Volunteering Section
                const Text(
                  'About Volunteering',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.menu_book_outlined,
                      color: colorScheme.primary,
                    ),
                    title: const Text(
                      'Volunteer Roles Guide',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    subtitle: const Text(
                      'Learn about official VEX competition volunteer roles',
                      style: TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.chevron_right, size: 20),
                    onTap: () => _openLink(
                      context,
                      launcher: () => _launchUrl(UrlUtils.volunteerRolesGuideUrl),
                      displayTarget: UrlUtils.volunteerRolesGuideUrl,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.school_outlined,
                      color: colorScheme.primary,
                    ),
                    title: const Text(
                      'VEX Certification Courses',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    subtitle: const Text(
                      'Head Referee and Judge Advisor training on VEX PD+',
                      style: TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.chevron_right, size: 20),
                    onTap: () => _openLink(
                      context,
                      launcher: () => _launchUrl(UrlUtils.certificationCourseUrl),
                      displayTarget: UrlUtils.certificationCourseUrl,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 24),

                // About RoboVolunteers Section
                const Text(
                  'About RoboVolunteers',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                _buildVersionCard(
                  context,
                  isDark,
                  serverInfo,
                  appEnv,
                ),
                const SizedBox(height: 10),
                Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.history_rounded,
                      color: colorScheme.primary,
                    ),
                    title: const Text(
                      'Change Log',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    subtitle: const Text(
                      'View recent updates and release notes',
                      style: TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.chevron_right, size: 20),
                    onTap: () => AppRouter.push(context, AppRoutes.changelog),
                  ),
                ),
                const SizedBox(height: 10),
                Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.code_rounded,
                      color: colorScheme.primary,
                    ),
                    title: const Text(
                      'View Source on GitHub',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    subtitle: const Text(
                      'FrogletApps/RoboVolunteers',
                      style: TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.chevron_right, size: 20),
                    onTap: () => _openLink(
                      context,
                      launcher: () => _launchUrl(UrlUtils.githubRepositoryUrl),
                      displayTarget: UrlUtils.githubRepositoryUrl,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.shield_outlined,
                      color: colorScheme.primary,
                    ),
                    title: const Text(
                      'Privacy Policy',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    subtitle: const Text(
                      'How RoboVolunteers handles and protects your data',
                      style: TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.chevron_right, size: 20),
                    onTap: () => AppRouter.push(context, AppRoutes.privacy),
                  ),
                ),
                const SizedBox(height: 10),
                Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.mail_outline_rounded,
                      color: colorScheme.primary,
                    ),
                    title: const Text(
                      'Contact Us',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    subtitle: const Text(
                      'Send feedback or report an issue',
                      style: TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.chevron_right, size: 20),
                    onTap: () => _showContactUsDialog(context),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVersionText(String text, TextStyle style) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        style: style,
      ),
    );
  }

  Widget _buildCopyInfoButton(
    BuildContext context, {
    required ServerInfoState serverInfo,
    required AppEnvironment appEnvironment,
  }) {
    return TextButton.icon(
      key: const ValueKey('copy_debug_info_button'),
      onPressed: () {
        final debugInfo = buildDebugInfoText(
          appVersion: _version,
          appEnvironment: appEnvironment,
          serverUrl: serverInfo.serverUrl,
          serverStatus: serverInfo.status,
          serverName: serverInfo.serverName,
          serverVersion: serverInfo.serverVersion,
          serverEnvironment: serverInfo.serverEnvironment,
        );
        Clipboard.setData(ClipboardData(text: debugInfo));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Debug info copied to clipboard'),
            duration: Duration(seconds: 2),
          ),
        );
      },
      icon: const Icon(Icons.copy, size: 16),
      label: const Text('Copy Info'),
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
      ),
    );
  }

  Widget _buildVersionValueContainer(
    BuildContext context, {
    required bool isDark,
    required Widget child,
    double? width,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Theme.of(context)
              .colorScheme
              .outlineVariant
              .withValues(alpha: 0.4),
        ),
      ),
      child: child,
    );
  }

  double _measureTextWidth(
    BuildContext context,
    String text,
    TextStyle? style,
    TextScaler textScaler,
  ) {
    final effectiveStyle = DefaultTextStyle.of(context).style.merge(style);
    final painter = TextPainter(
      text: TextSpan(text: text, style: effectiveStyle),
      textDirection: Directionality.of(context),
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    return painter.width.ceilToDouble() + 4.0;
  }

  Widget _buildVersionEntry(
    BuildContext context, {
    required bool isDark,
    required double maxWidth,
    required double labelWidth,
    required double? alignedLabelWidth,
    required double minBoxWidth,
    required String label,
    required TextStyle labelStyle,
    required String displayValue,
    required TextStyle valueStyle,
  }) {
    const labelFieldGap = 12.0;
    final effectiveLabelWidth = alignedLabelWidth ?? labelWidth;
    final canPlaceSideBySide =
        effectiveLabelWidth + labelFieldGap + minBoxWidth <= maxWidth;

    if (canPlaceSideBySide) {
      final labelWidget = Text(
        label,
        style: labelStyle,
        maxLines: 1,
        softWrap: false,
      );
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (alignedLabelWidth != null)
            ConstrainedBox(
              constraints: BoxConstraints(minWidth: alignedLabelWidth),
              child: labelWidget,
            )
          else
            labelWidget,
          const SizedBox(width: labelFieldGap),
          Expanded(
            child: _buildVersionValueContainer(
              context,
              isDark: isDark,
              child: _buildVersionText(displayValue, valueStyle),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: labelStyle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),
        _buildVersionValueContainer(
          context,
          isDark: isDark,
          width: double.infinity,
          child: _buildVersionText(displayValue, valueStyle),
        ),
      ],
    );
  }

  /// Version Card with a single top-right Copy Info button and RoboVolunteers / Server version rows
  Widget _buildVersionCard(
    BuildContext context,
    bool isDark,
    ServerInfoState serverInfo,
    AppEnvironment appEnvironment,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final labelStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: colorScheme.onSurfaceVariant,
    );
    const activeVersionStyle = TextStyle(
      fontFamily: 'monospace',
      fontWeight: FontWeight.bold,
      fontSize: 15,
    );
    final placeholderVersionStyle = TextStyle(
      fontSize: 14,
      color: colorScheme.onSurfaceVariant,
    );

    const appLabel = 'RoboVolunteers';
    final cleanVersion = _version.trim();
    final appDisplayValue =
        cleanVersion.startsWith('v') ? cleanVersion : 'v$cleanVersion';

    final serverLabel = serverInfo.serverName ?? 'RoboApps Server';
    final serverVersion = serverInfo.serverVersion;
    final serverDisplayValue = serverVersion ??
        (serverInfo.status == ServerInfoStatus.checking
            ? 'Checking...'
            : 'Unavailable');
    final serverValueStyle =
        serverVersion != null ? activeVersionStyle : placeholderVersionStyle;

    return Card(
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final textScaler = MediaQuery.textScalerOf(context);
            final maxWidth = constraints.maxWidth;

            const titleStyle = TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
            );
            const currentVersionTitle = 'Current Version';
            const copyInfoLabel = 'Copy Info';
            final titleWidth = _measureTextWidth(
              context,
              currentVersionTitle,
              titleStyle,
              textScaler,
            );
            final copyBtnWidth = (_measureTextWidth(
                      context,
                      copyInfoLabel,
                      Theme.of(context).textTheme.labelLarge,
                      textScaler,
                    ) +
                    52.0)
                .clamp(84.0, double.infinity);

            final headerFitsSingleLine =
                (18.0 + 8.0 + titleWidth + 8.0 + copyBtnWidth) <= maxWidth;

            final copyInfoButton = _buildCopyInfoButton(
              context,
              serverInfo: serverInfo,
              appEnvironment: appEnvironment,
            );

            const boxChromeWidth = 26.0;
            const labelFieldGap = 12.0;

            final appLabelWidth = _measureTextWidth(
              context,
              appLabel,
              labelStyle,
              textScaler,
            );
            final appValueWidth = _measureTextWidth(
              context,
              appDisplayValue,
              activeVersionStyle,
              textScaler,
            );
            final appMinBoxWidth = boxChromeWidth + appValueWidth;

            final serverLabelWidth = _measureTextWidth(
              context,
              serverLabel,
              labelStyle,
              textScaler,
            );
            final serverValueWidth = _measureTextWidth(
              context,
              serverDisplayValue,
              serverValueStyle,
              textScaler,
            );
            final serverMinBoxWidth = boxChromeWidth + serverValueWidth;

            final candidateAlignedLabelWidth =
                math.max(appLabelWidth, serverLabelWidth);
            final bothAlignSideBySide =
                candidateAlignedLabelWidth + labelFieldGap + appMinBoxWidth <=
                    maxWidth &&
                candidateAlignedLabelWidth +
                        labelFieldGap +
                        serverMinBoxWidth <=
                    maxWidth;

            final alignedWidth =
                bothAlignSideBySide ? candidateAlignedLabelWidth : null;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (headerFitsSingleLine)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          currentVersionTitle,
                          style: titleStyle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      copyInfoButton,
                    ],
                  )
                else ...[
                  Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          currentVersionTitle,
                          style: titleStyle,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  copyInfoButton,
                ],
                const SizedBox(height: 4),
                Text(
                  'Use this to let a developer know what version you are using if you encounter an issue.',
                  style: TextStyle(
                    fontSize: 13,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                _buildVersionEntry(
                  context,
                  isDark: isDark,
                  maxWidth: maxWidth,
                  labelWidth: appLabelWidth,
                  alignedLabelWidth: alignedWidth,
                  minBoxWidth: appMinBoxWidth,
                  label: appLabel,
                  labelStyle: labelStyle,
                  displayValue: appDisplayValue,
                  valueStyle: activeVersionStyle,
                ),
                const SizedBox(height: 10),
                _buildVersionEntry(
                  context,
                  isDark: isDark,
                  maxWidth: maxWidth,
                  labelWidth: serverLabelWidth,
                  alignedLabelWidth: alignedWidth,
                  minBoxWidth: serverMinBoxWidth,
                  label: serverLabel,
                  labelStyle: labelStyle,
                  displayValue: serverDisplayValue,
                  valueStyle: serverValueStyle,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
