import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/url_utils.dart';

/// Screen displaying the RoboVolunteers Privacy Policy offline from local assets.
class PrivacyPolicyScreen extends StatefulWidget {
  final String? privacyAssetPath;
  final Future<bool> Function(String url)? onOpenUrl;

  const PrivacyPolicyScreen({
    super.key,
    this.privacyAssetPath,
    this.onOpenUrl,
  });

  @override
  State<PrivacyPolicyScreen> createState() => _PrivacyPolicyScreenState();
}

class _PrivacyPolicyScreenState extends State<PrivacyPolicyScreen> {
  late Future<String> _privacyPolicyFuture;

  @override
  void initState() {
    super.initState();
    final path = widget.privacyAssetPath ?? 'assets/privacy.md';
    _privacyPolicyFuture = rootBundle.loadString(path, cache: false);
  }

  void _reloadPrivacyPolicy() {
    setState(() {
      final path = widget.privacyAssetPath ?? 'assets/privacy.md';
      _privacyPolicyFuture = rootBundle.loadString(path, cache: false);
    });
  }

  Future<void> _openWebPolicy(BuildContext context) async {
    const urlStr = UrlUtils.privacyPolicyUrl;
    try {
      final launched = widget.onOpenUrl != null
          ? await widget.onOpenUrl!(urlStr)
          : await UrlUtils.openExternalUrl(urlStr);
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not open https://robovolunteers.link/privacy in browser.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open web link.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _handleMarkdownLinkTap(
    BuildContext context,
    String? href,
  ) async {
    if (href == null || href.trim().isEmpty) return;
    final trimmed = href.trim();
    if (trimmed.startsWith('mailto:')) {
      final email = trimmed.substring('mailto:'.length);
      if (email.isNotEmpty) {
        await UrlUtils.openEmail(recipientEmail: email);
      }
      return;
    }
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      if (widget.onOpenUrl != null) {
        await widget.onOpenUrl!(trimmed);
      } else {
        await UrlUtils.openExternalUrl(trimmed);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacy Policy'),
        actions: [
          if (!kIsWeb)
            IconButton(
              icon: const Icon(Icons.open_in_browser_rounded),
              tooltip: 'Open in Browser',
              onPressed: () => _openWebPolicy(context),
            ),
        ],
      ),
      body: FutureBuilder<String>(
        future: _privacyPolicyFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: Colors.redAccent,
                      size: 40,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Unable to load privacy policy',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${snapshot.error}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, color: Colors.grey),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _reloadPrivacyPolicy,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }

          final content = snapshot.data ?? '';

          return Scrollbar(
            child: ListView(
              padding: const EdgeInsets.symmetric(
                horizontal: 20.0,
                vertical: 20.0,
              ),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        MarkdownBody(
                          data: content,
                          selectable: true,
                          onTapLink: (_, href, __) =>
                              _handleMarkdownLinkTap(context, href),
                          styleSheet: MarkdownStyleSheet(
                            h1: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                              height: 1.3,
                            ),
                            h2: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                              height: 1.3,
                            ),
                            h3: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.primary,
                              height: 1.3,
                            ),
                            p: TextStyle(
                              fontSize: 13.5,
                              height: 1.5,
                              color: isDark
                                  ? const Color(0xFFD1D5DB)
                                  : const Color(0xFF374151),
                            ),
                            listBullet: TextStyle(
                              fontSize: 13.5,
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.bold,
                            ),
                            horizontalRuleDecoration: BoxDecoration(
                              border: Border(
                                top: BorderSide(
                                  color: isDark
                                      ? const Color(0xFF374151)
                                      : const Color(0xFFE5E7EB),
                                  width: 1,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 32),

                        // Footer with web link (mobile/desktop app only)
                        if (!kIsWeb) ...[
                          const SizedBox(height: 16),
                          Center(
                            child: TextButton.icon(
                              onPressed: () => _openWebPolicy(context),
                              icon: const Icon(Icons.public, size: 16),
                              label: const Text(
                                'View on robovolunteers.link/privacy',
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
