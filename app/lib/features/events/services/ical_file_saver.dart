import 'ical_file_saver_stub.dart'
    if (dart.library.js_interop) 'ical_file_saver_web.dart'
    if (dart.library.io) 'ical_file_saver_io.dart' as impl;
import 'ical_file_saver_types.dart';

export 'ical_file_saver_types.dart';

/// Persists or downloads a generated `.ics` calendar file for the active platform.
Future<IcalSaveResult> saveIcalFilePlatform({
  required String fileName,
  required String content,
}) {
  return impl.saveIcalFilePlatform(fileName: fileName, content: content);
}
