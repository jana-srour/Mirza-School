import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

Future<String> writeDraftFile(String userId, String id, Uint8List bytes) async {
  final supportDirectory = await getApplicationSupportDirectory();
  final directory = Directory(
    '${supportDirectory.path}${Platform.pathSeparator}batch_upload_drafts${Platform.pathSeparator}$userId',
  );
  if (!await directory.exists()) await directory.create(recursive: true);
  final file = File('${directory.path}${Platform.pathSeparator}$id');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

Future<Uint8List> readDraftFile(String path) => File(path).readAsBytes();

Future<bool> draftFileExists(String path) => File(path).exists();

Future<void> deleteDraftFile(String path) async {
  final file = File(path);
  if (await file.exists()) await file.delete();
}
