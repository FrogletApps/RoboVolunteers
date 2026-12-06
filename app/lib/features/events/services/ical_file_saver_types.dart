import 'package:flutter/foundation.dart';

/// Platform delivery outcome for an exported `.ics` calendar file.
enum IcalExportOutcome {
  downloaded,
  opened,
  saved,
  unsupported,
}

@immutable
class IcalSaveResult {
  final IcalExportOutcome outcome;
  final String? savedPath;

  const IcalSaveResult({
    required this.outcome,
    this.savedPath,
  });
}
