import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../volunteering/models/signup_model.dart';
import '../models/event_model.dart';
import '../utils/ical_utils.dart';
import 'ical_file_saver.dart';

export 'ical_file_saver_types.dart';

typedef IcalPlatformSaver = Future<IcalSaveResult> Function({
  required String fileName,
  required String content,
});

@immutable
class IcalExportResult {
  final IcalExportOutcome outcome;
  final String fileName;
  final String content;
  final int eventCount;
  final String? savedPath;

  const IcalExportResult({
    required this.outcome,
    required this.fileName,
    required this.content,
    required this.eventCount,
    this.savedPath,
  });
}

class IcalExportService {
  final IcalPlatformSaver _saver;
  final DateTime Function() _clock;

  IcalExportService({
    IcalPlatformSaver? saver,
    DateTime Function()? clock,
  })  : _saver = saver ?? saveIcalFilePlatform,
        _clock = clock ?? DateTime.now;

  /// Generates and exports an `.ics` file for a single [event], returning
  /// `null` if [event.startDate] cannot be parsed.
  Future<IcalExportResult?> exportEvent(
    EventModel event, {
    EventSignupModel? userSignup,
  }) {
    final cleanSku = event.sku.trim().toUpperCase();
    final calendarName =
        event.name.trim().isNotEmpty ? event.name.trim() : 'RoboVolunteers';

    return exportEvents(
      events: [event],
      userSignupsBySku: (userSignup != null && cleanSku.isNotEmpty)
          ? {cleanSku: userSignup}
          : const {},
      fileName: buildEventIcalFileName(event),
      calendarName: calendarName,
    );
  }

  /// Generates and exports an `.ics` file for [events], returning `null` if
  /// none of the events have parseable dates.
  Future<IcalExportResult?> exportEvents({
    required Iterable<EventModel> events,
    Map<String, EventSignupModel> userSignupsBySku = const {},
    required String fileName,
    required String calendarName,
  }) async {
    final spans = resolveUniqueIcalEventSpans(events);
    if (spans.isEmpty) {
      return null;
    }

    final ics = generateEventsIcal(
      events: spans.map((s) => s.event),
      userSignupsBySku: userSignupsBySku,
      calendarName: calendarName,
      dtStamp: _clock(),
    );
    if (ics == null) {
      return null;
    }

    final saveResult = await _saver(
      fileName: fileName,
      content: ics,
    );

    return IcalExportResult(
      outcome: saveResult.outcome,
      fileName: fileName,
      content: ics,
      eventCount: spans.length,
      savedPath: saveResult.savedPath,
    );
  }
}

final icalExportServiceProvider = Provider<IcalExportService>((ref) {
  return IcalExportService();
});

/// Displays concise user feedback after an `.ics` export attempt.
Future<void> showIcalExportFeedback(
  BuildContext context,
  IcalExportResult? result, {
  String emptyMessage = 'No valid event dates available to export.',
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;

  if (result == null) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(emptyMessage),
          behavior: SnackBarBehavior.floating,
        ),
      );
    return;
  }

  final isSingle = result.eventCount == 1;
  String message;
  SnackBarAction? action;

  switch (result.outcome) {
    case IcalExportOutcome.downloaded:
      message = isSingle
          ? 'Exported ${result.fileName}'
          : 'Exported ${result.eventCount} events to ${result.fileName}';
    case IcalExportOutcome.opened:
      message = isSingle
          ? 'Opened ${result.fileName} in your calendar app'
          : 'Opened ${result.eventCount} events (${result.fileName})';
    case IcalExportOutcome.saved:
      message = isSingle
          ? 'Saved ${result.fileName}'
          : 'Saved ${result.eventCount} events to ${result.fileName}';
      action = SnackBarAction(
        label: 'Copy .ics',
        onPressed: () {
          Clipboard.setData(ClipboardData(text: result.content));
        },
      );
    case IcalExportOutcome.unsupported:
      await Clipboard.setData(ClipboardData(text: result.content));
      message = 'Copied ${result.fileName} to clipboard';
  }

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        action: action,
        behavior: SnackBarBehavior.floating,
      ),
    );
}
