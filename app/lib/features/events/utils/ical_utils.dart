import 'dart:convert';

import '../../../core/constants/roles.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/utils/url_utils.dart';
import '../../volunteering/models/signup_model.dart';
import '../models/event_model.dart';
import 'calendar_utils.dart';

/// Escapes text values according to RFC 5545 Section 3.3.11 (TEXT).
String escapeIcalText(String value) {
  final sanitized = StringBuffer();
  for (final rune in value.runes) {
    // Strip NUL and disallowed ASCII control chars while keeping \t, \n, \r.
    if ((rune < 0x20 && rune != 0x09 && rune != 0x0A && rune != 0x0D) ||
        rune == 0x7F) {
      continue;
    }
    sanitized.writeCharCode(rune);
  }

  return sanitized
      .toString()
      .replaceAll('\\', '\\\\')
      .replaceAll(';', '\\;')
      .replaceAll(',', '\\,')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .replaceAll('\n', '\\n');
}

/// Folds an RFC 5545 content line at 75 UTF-8 octets using CRLF + single space,
/// without splitting multi-byte UTF-8 characters.
String foldIcalLine(String line) {
  final bytes = utf8.encode(line);
  if (bytes.length <= 75) {
    return line;
  }

  final out = StringBuffer();
  final current = StringBuffer();
  var currentByteCount = 0;
  var isFirstLine = true;

  for (final rune in line.runes) {
    final char = String.fromCharCode(rune);
    final charBytes = utf8.encode(char).length;
    final limit = isFirstLine ? 75 : 74;

    if (currentByteCount > 0 && currentByteCount + charBytes > limit) {
      out.write(current.toString());
      out.write('\r\n ');
      current.clear();
      currentByteCount = 0;
      isFirstLine = false;
    }

    current.write(char);
    currentByteCount += charBytes;
  }

  if (current.isNotEmpty) {
    out.write(current.toString());
  }

  return out.toString();
}

/// Formats a date as an RFC 5545 DATE value (`YYYYMMDD`).
String formatIcalDate(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y$m$d';
}

/// Formats a timestamp as an RFC 5545 UTC DATE-TIME value (`YYYYMMDDTHHMMSSZ`).
String formatIcalUtcTimestamp(DateTime dt) {
  final utc = dt.toUtc();
  final y = utc.year.toString().padLeft(4, '0');
  final m = utc.month.toString().padLeft(2, '0');
  final d = utc.day.toString().padLeft(2, '0');
  final hh = utc.hour.toString().padLeft(2, '0');
  final mm = utc.minute.toString().padLeft(2, '0');
  final ss = utc.second.toString().padLeft(2, '0');
  return '$y$m$d' 'T' '$hh$mm$ss' 'Z';
}

String _slugify(String value, {int maxLength = 48}) {
  final lower = value.trim().toLowerCase();
  final replaced = lower.replaceAll(RegExp(r'[^a-z0-9]+'), '-');
  final trimmed = replaced.replaceAll(RegExp(r'^-+|-+$'), '');
  if (trimmed.length <= maxLength) {
    return trimmed;
  }
  return trimmed.substring(0, maxLength).replaceAll(RegExp(r'-+$'), '');
}

String _sanitizeSkuForFile(String rawSku) {
  return rawSku.trim().toUpperCase().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
}

/// Builds a filesystem-safe `.ics` filename for a single [event].
String buildEventIcalFileName(EventModel event) {
  final sanitizedSku = _sanitizeSkuForFile(event.sku);
  if (sanitizedSku.isNotEmpty) {
    return '$sanitizedSku.ics';
  }
  final slug = _slugify(event.name);
  if (slug.isNotEmpty) {
    return '$slug.ics';
  }
  return 'robovolunteers-event.ics';
}

/// Builds a filesystem-safe `.ics` filename for a collection of events.
String buildEventsIcalFileName(String suffix) {
  final sanitized = _slugify(suffix, maxLength: 48);
  final effectiveSuffix = sanitized.isNotEmpty ? sanitized : 'events';
  return 'robovolunteers-$effectiveSuffix.ics';
}

/// Builds a human-readable location string from [event] fields, skipping empty
/// parts and consecutive case-insensitive duplicates.
String buildEventIcalLocation(EventModel event) {
  final candidates = [
    event.venue,
    event.city,
    event.region,
    event.country,
  ];
  final parts = <String>[];
  String? lastLower;
  for (final raw in candidates) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) continue;
    final lower = trimmed.toLowerCase();
    if (lower == lastLower) continue;
    parts.add(trimmed);
    lastLower = lower;
  }
  return parts.join(', ');
}

/// Builds a structured VEVENT description for [event], optionally annotated with
/// the current user's [userSignup] status and offered roles.
String buildEventIcalDescription(
  EventModel event, {
  EventSignupModel? userSignup,
}) {
  final lines = <String>[];

  final program = event.program.trim();
  if (program.isNotEmpty) {
    lines.add('Program: $program');
  }

  final season = event.season.trim();
  if (season.isNotEmpty) {
    lines.add('Season: $season');
  }

  final cleanSku = event.sku.trim().toUpperCase();
  if (cleanSku.isNotEmpty) {
    lines.add('SKU: $cleanSku');
  }

  if (userSignup != null) {
    final statusSuffix = userSignup.epVerified ? ' (EP Verified)' : '';
    lines.add('Your Status: ${userSignup.status.label}$statusSuffix');

    final roleLabels = <String>[];
    var hasOther = false;
    final otherDesc = userSignup.otherRoleDescription?.trim();
    for (final role in userSignup.roleEnums) {
      if (role == VolunteerRole.other) {
        hasOther = true;
        if (otherDesc != null && otherDesc.isNotEmpty) {
          roleLabels.add('${role.label} ($otherDesc)');
        } else {
          roleLabels.add(role.label);
        }
      } else {
        roleLabels.add(role.label);
      }
    }
    if (!hasOther && otherDesc != null && otherDesc.isNotEmpty) {
      roleLabels.add('${VolunteerRole.other.label} ($otherDesc)');
    }
    if (roleLabels.isNotEmpty) {
      lines.add('Your Roles: ${roleLabels.join(', ')}');
    }
  }

  if (cleanSku.isNotEmpty) {
    lines.add('VEX Events: ${UrlUtils.getVexEventsUrl(cleanSku)}');
    lines.add(
      'RoboVolunteers: https://robovolunteers.link${AppRoutes.eventPath(cleanSku)}',
    );
  }

  return lines.join('\n');
}

/// Deduplicates [events] by normalized SKU (preserving first occurrence when SKU
/// is non-empty), parses valid calendar spans, and sorts chronologically.
List<EventDateSpan> resolveUniqueIcalEventSpans(Iterable<EventModel> events) {
  final seenSkus = <String>{};
  final uniqueEvents = <EventModel>[];

  for (final event in events) {
    final cleanSku = event.sku.trim().toUpperCase();
    if (cleanSku.isNotEmpty && !seenSkus.add(cleanSku)) {
      continue;
    }
    uniqueEvents.add(event);
  }

  return resolveEventDateSpans(uniqueEvents);
}

String _buildEventUid(EventDateSpan span) {
  final cleanSku = _sanitizeSkuForFile(span.event.sku).toLowerCase();
  if (cleanSku.isNotEmpty) {
    return '$cleanSku@robovolunteers.link';
  }
  final slug = _slugify(span.event.name);
  final prefix = slug.isNotEmpty ? slug : 'event';
  return '$prefix-${formatIcalDate(span.start)}@robovolunteers.link';
}

/// Generates an RFC 5545 VCALENDAR string for [events], or `null` if none of
/// the provided events have parseable start dates.
String? generateEventsIcal({
  required Iterable<EventModel> events,
  Map<String, EventSignupModel> userSignupsBySku = const {},
  String calendarName = 'RoboVolunteers Events',
  DateTime? dtStamp,
}) {
  final spans = resolveUniqueIcalEventSpans(events);
  if (spans.isEmpty) {
    return null;
  }

  final normalizedSignups = <String, EventSignupModel>{
    for (final entry in userSignupsBySku.entries)
      entry.key.trim().toUpperCase(): entry.value,
  };

  final stamp = formatIcalUtcTimestamp(dtStamp ?? DateTime.now().toUtc());
  final lines = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//FrogletApps//RoboVolunteers//EN',
    'CALSCALE:GREGORIAN',
    'METHOD:PUBLISH',
    'X-WR-CALNAME:${escapeIcalText(calendarName)}',
  ];

  for (final span in spans) {
    final event = span.event;
    final cleanSku = event.sku.trim().toUpperCase();
    final signup = cleanSku.isNotEmpty ? normalizedSignups[cleanSku] : null;
    final exclusiveEnd = DateTime.utc(
      span.end.year,
      span.end.month,
      span.end.day + 1,
    );

    final summaryRaw = event.name.trim().isNotEmpty
        ? event.name.trim()
        : (cleanSku.isNotEmpty ? cleanSku : 'RoboVolunteers Event');
    final location = buildEventIcalLocation(event);
    final description = buildEventIcalDescription(event, userSignup: signup);
    final program = event.program.trim();
    final status =
        (signup != null && signup.isAvailable) ? 'TENTATIVE' : 'CONFIRMED';

    lines.add('BEGIN:VEVENT');
    lines.add('UID:${_buildEventUid(span)}');
    lines.add('DTSTAMP:$stamp');
    lines.add('DTSTART;VALUE=DATE:${formatIcalDate(span.start)}');
    lines.add('DTEND;VALUE=DATE:${formatIcalDate(exclusiveEnd)}');
    lines.add('SUMMARY:${escapeIcalText(summaryRaw)}');
    if (location.isNotEmpty) {
      lines.add('LOCATION:${escapeIcalText(location)}');
    }
    if (description.isNotEmpty) {
      lines.add('DESCRIPTION:${escapeIcalText(description)}');
    }
    if (cleanSku.isNotEmpty) {
      lines.add('URL:${UrlUtils.getVexEventsUrl(cleanSku)}');
    }
    if (program.isNotEmpty) {
      lines.add('CATEGORIES:${escapeIcalText(program)}');
    }
    lines.add('STATUS:$status');
    lines.add('END:VEVENT');
  }

  lines.add('END:VCALENDAR');

  final folded = lines.map(foldIcalLine).join('\r\n');
  return '$folded\r\n';
}

/// Generates an RFC 5545 VCALENDAR string for a single [event], or `null` if
/// [event.startDate] cannot be parsed.
String? generateSingleEventIcal(
  EventModel event, {
  EventSignupModel? userSignup,
  DateTime? dtStamp,
}) {
  final cleanSku = event.sku.trim().toUpperCase();
  final calendarName =
      event.name.trim().isNotEmpty ? event.name.trim() : 'RoboVolunteers';

  return generateEventsIcal(
    events: [event],
    userSignupsBySku: (userSignup != null && cleanSku.isNotEmpty)
        ? {cleanSku: userSignup}
        : const {},
    calendarName: calendarName,
    dtStamp: dtStamp,
  );
}
