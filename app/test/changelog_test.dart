import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:robovolunteers/features/settings/screens/changelog_screen.dart';

String getPubspecVersion() {
  final pubspecFile = File('pubspec.yaml');
  if (!pubspecFile.existsSync()) {
    throw StateError('pubspec.yaml not found at ${Directory.current.path}');
  }
  final content = pubspecFile.readAsStringSync();
  final match =
      RegExp(r'^version:\s*([^\s]+)', multiLine: true).firstMatch(content);
  if (match == null) {
    throw StateError('Could not find version in pubspec.yaml');
  }
  return match.group(1)!.trim();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final currentVersion = getPubspecVersion();

  setUpAll(() {
    PackageInfo.setMockInitialValues(
      appName: 'RoboVolunteers',
      packageName: 'link.robovolunteers.app',
      version: currentVersion.split('+').first,
      buildNumber:
          currentVersion.contains('+') ? currentVersion.split('+').last : '',
      buildSignature: '',
    );
  });

  group('ChangeLog Parsing & Version Alignment', () {
    test('parses markdown into structured releases', () {
      const sample = '''
# Change Log

## 2026.12.6+60

- **Change Log**: Added an in-app Change Log screen.
- **Calendar View (`robovolunteers.link/calendar`)**: Added monthly view.
- Simple bullet without bold title.
1. Numbered item.

### 2026.11.29+52

- **VEX Events Links**: Fixed broken links.
''';

      final releases = parseChangeLogReleases(sample);
      expect(releases.length, 2);
      expect(releases[0].title, '2026.12.6+60');
      expect(releases[0].itemCount, 4);
      expect(releases[0].markdownContent.contains('Change Log'), isTrue);
      expect(
        releases[0].markdownContent.contains('robovolunteers.link/calendar'),
        isTrue,
      );

      expect(releases[1].title, '2026.11.29+52');
      expect(releases[1].itemCount, 1);
      expect(releases[1].markdownContent.contains('VEX Events Links'), isTrue);
    });

    test('falls back to Release Notes when no section headings exist', () {
      const sample = '- **Quick Fix**: Single line update.';
      final releases = parseChangeLogReleases(sample);
      expect(releases.length, 1);
      expect(releases[0].title, 'Release Notes');
      expect(releases[0].itemCount, 1);
      expect(releases[0].markdownContent, sample);
    });

    test('top changelog release title matches current version in pubspec.yaml',
        () async {
      final raw = await loadChangeLogMarkdown();
      final releases = parseChangeLogReleases(raw);

      expect(
        releases.isNotEmpty,
        isTrue,
        reason: 'Changelog must contain at least one release',
      );
      expect(
        releases.first.title,
        equals(currentVersion),
        reason:
            'The most recent changelog heading at the top of changeLog.md ("${releases.first.title}") '
            'must match the current pubspec.yaml version ("$currentVersion"). '
            'Please update changeLog.md to include "## $currentVersion" as the top section heading.',
      );
    });

    test(
        'app/assets/changeLog.md exists and top release matches current pubspec.yaml version',
        () {
      final assetFile = File('assets/changeLog.md');
      expect(
        assetFile.existsSync(),
        isTrue,
        reason: 'assets/changeLog.md must exist as the single changelog file',
      );
      final content = assetFile.readAsStringSync();
      final releases = parseChangeLogReleases(content);
      expect(
        releases.isNotEmpty,
        isTrue,
        reason: 'Changelog must contain at least one release',
      );
      expect(
        releases.first.title,
        equals(currentVersion),
        reason:
            'The top release title in assets/changeLog.md must match pubspec.yaml version ($currentVersion)',
      );
    });
  });

  group('ChangeLogScreen Widget Tests', () {
    testWidgets('renders release history with current version as top item',
        (tester) async {
      tester.view.physicalSize = const Size(800, 4800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: ChangeLogScreen(),
        ),
      );

      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();

      // 1. Check AppBar
      expect(find.text('Change Log'), findsOneWidget);

      // 2. Check Release History header and verify current version is the top release title
      expect(find.text('Release History'), findsOneWidget);
      expect(find.text(currentVersion), findsOneWidget);

      // 3. Check markdown content is present
      expect(
        find.textContaining('Calendar Export', findRichText: true),
        findsWidgets,
      );
      expect(
        find.textContaining('Admin Portal', findRichText: true),
        findsWidgets,
      );
    });

    testWidgets('filters items when search query is entered', (tester) async {
      tester.view.physicalSize = const Size(800, 4800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: ChangeLogScreen(),
        ),
      );

      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();

      // Search for specific keyword
      await tester.enterText(find.byType(TextField), 'Admin Portal');
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Admin Portal', findRichText: true),
        findsWidgets,
      );

      // Search for something non-existent
      await tester.enterText(find.byType(TextField), 'xyznonexistent123');
      await tester.pumpAndSettle();

      expect(
        find.textContaining('No changelog entries found'),
        findsOneWidget,
      );
      expect(find.text('Clear search'), findsOneWidget);

      // Clear search
      await tester.tap(find.text('Clear search'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Calendar Export', findRichText: true),
        findsWidgets,
      );
      expect(
        find.textContaining('Admin Portal', findRichText: true),
        findsWidgets,
      );
    });

    testWidgets('renders error view on failed asset load and allows retry',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ChangeLogScreen(
            changelogAssetPath: 'invalid/path/nonexistent.md',
          ),
        ),
      );

      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();

      expect(find.text('Unable to load change log'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });
  });
}
