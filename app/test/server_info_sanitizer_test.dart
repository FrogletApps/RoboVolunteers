import 'package:flutter_test/flutter_test.dart';
import 'package:robovolunteers/core/utils/server_info_sanitizer.dart';

void main() {
  group('server_info_sanitizer', () {
    test('sanitizeServerText strips ANSI escapes, line breaks, BiDi, and zero-width chars', () {
      const dirty =
          '\u001B[31mRoboApps\tServer\r\n(Test)\u202E\u200B\uFEFF\u0007\u001B]0;title\u0007';
      expect(
        sanitizeServerText(dirty, maxLength: maxServerNameLength),
        equals('RoboApps Server (Test)'),
      );
    });

    test('sanitizeServerText enforces max code-point length without splitting surrogate pairs', () {
      const text = 'RoboApps 🚀🔥✨ Server';
      final truncated = sanitizeServerText(text, maxLength: 10);
      expect(truncated, equals('RoboApps 🚀'));
    });

    test('sanitizeServerName and sanitizeServerVersion handle empty and non-string values', () {
      expect(sanitizeServerName(null), isNull);
      expect(sanitizeServerName(123), isNull);
      expect(sanitizeServerName('   \n\t  '), isNull);
      expect(sanitizeServerVersion('\u001B[32mv2026.12.3+1\u001B[0m'), equals('v2026.12.3+1'));
    });

    test('parseServerInfoFromResponse parses valid JSON and falls back to x-server-version header', () {
      final info = parseServerInfoFromResponse(
        body: '{"server":"RoboApps Server","version":"v2026.12.3+1","environment":"live"}',
      );
      expect(info.hasAny, isTrue);
      expect(info.serverName, equals('RoboApps Server'));
      expect(info.serverVersion, equals('v2026.12.3+1'));
      expect(info.serverEnvironment, equals('live'));

      final headerFallback = parseServerInfoFromResponse(
        body: '{"server":"RoboApps Server (Test)"}',
        headers: const {'X-Server-Version': 'v2026.12.3+9'},
      );
      expect(headerFallback.serverName, equals('RoboApps Server (Test)'));
      expect(headerFallback.serverVersion, equals('v2026.12.3+9'));
    });

    test('parseServerInfoFromResponse ignores malformed or oversized JSON bodies', () {
      final htmlBody = parseServerInfoFromResponse(
        body: '<html><body>Error</body></html>',
        headers: const {'x-server-version': 'v2026.12.3+1'},
      );
      expect(htmlBody.serverName, isNull);
      expect(htmlBody.serverVersion, equals('v2026.12.3+1'));

      final oversized = '{"server":"RoboApps","version":"v1","pad":"${'a' * maxServerInfoResponseLength}"}';
      final oversizedResult = parseServerInfoFromResponse(body: oversized);
      expect(oversizedResult.hasAny, isFalse);
    });
  });
}
