import 'dart:typed_data';

Future<String> writeDraftFile(
  String userId,
  String id,
  Uint8List bytes,
) async => throw UnsupportedError('Draft files require a native file system.');

Future<Uint8List> readDraftFile(String path) async =>
    throw UnsupportedError('Draft files require a native file system.');

Future<bool> draftFileExists(String path) async =>
    throw UnsupportedError('Draft files require a native file system.');

Future<void> deleteDraftFile(String path) async =>
    throw UnsupportedError('Draft files require a native file system.');
