import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ical_file_saver_types.dart';

Future<IcalSaveResult> saveIcalFilePlatform({
  required String fileName,
  required String content,
}) async {
  try {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(utf8.encode(content), flush: true);

    try {
      final launched = await launchUrl(
        Uri.file(file.path),
        mode: LaunchMode.externalApplication,
      );
      if (launched) {
        return IcalSaveResult(
          outcome: IcalExportOutcome.opened,
          savedPath: file.path,
        );
      }
    } catch (e) {
      debugPrint('Unable to open exported .ics file with system app: $e');
    }

    return IcalSaveResult(
      outcome: IcalExportOutcome.saved,
      savedPath: file.path,
    );
  } catch (e) {
    debugPrint('Unable to write exported .ics file: $e');
    return const IcalSaveResult(outcome: IcalExportOutcome.unsupported);
  }
}
