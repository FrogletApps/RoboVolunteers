import 'ical_file_saver_types.dart';

Future<IcalSaveResult> saveIcalFilePlatform({
  required String fileName,
  required String content,
}) async {
  return const IcalSaveResult(outcome: IcalExportOutcome.unsupported);
}
