import 'dart:convert';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'batch_upload_file_store_stub.dart'
    if (dart.library.io) 'batch_upload_file_store_io.dart'
    as file_store;

class BatchUploadDraftFile {
  final String id;
  final PlatformFile file;
  final String status;
  final String? error;

  const BatchUploadDraftFile({
    required this.id,
    required this.file,
    required this.status,
    this.error,
  });
}

class BatchUploadDraft {
  final String? category;
  final String? subfolder;
  final List<BatchUploadDraftFile> files;

  const BatchUploadDraft({
    this.category,
    this.subfolder,
    this.files = const [],
  });
}

class BatchUploadDraftStore {
  static const _preferencePrefix = 'admin_batch_upload_draft_';
  static final _random = Random.secure();
  static final Map<String, BatchUploadDraft> _webDrafts = {};
  static Future<void> _saveQueue = Future<void>.value();

  static String get _userId {
    try {
      return Supabase.instance.client.auth.currentUser?.id ?? 'signed_out';
    } on StateError {
      return 'signed_out';
    } on AssertionError {
      return 'signed_out';
    }
  }

  static String get _preferenceKey => '$_preferencePrefix$_userId';

  static Future<BatchUploadDraftFile> storeFile(PlatformFile file) async {
    final id =
        '${DateTime.now().microsecondsSinceEpoch}_${_random.nextInt(0x7fffffff)}';
    final bytes = await _readBytes(file);
    final savedFile = PlatformFile(
      name: file.name,
      size: bytes.length,
      bytes: bytes,
    );

    if (kIsWeb) {
      return BatchUploadDraftFile(id: id, file: savedFile, status: 'ready');
    }

    final savedPath = await file_store.writeDraftFile(_userId, id, bytes);
    return BatchUploadDraftFile(
      id: id,
      file: PlatformFile(
        name: file.name,
        size: bytes.length,
        path: savedPath,
        bytes: bytes,
      ),
      status: 'ready',
    );
  }

  static Future<BatchUploadDraft> load() async {
    if (kIsWeb) {
      return _webDrafts[_userId] ?? const BatchUploadDraft();
    }

    final prefs = await SharedPreferences.getInstance();
    final encoded = prefs.getString(_preferenceKey);
    if (encoded == null) return const BatchUploadDraft();

    final data = jsonDecode(encoded) as Map<String, dynamic>;
    final files = <BatchUploadDraftFile>[];
    for (final entry in data['files'] as List<dynamic>) {
      final metadata = entry as Map<String, dynamic>;
      final path = metadata['path'] as String;
      final fileExists = await file_store.draftFileExists(path);
      final bytes = fileExists ? await file_store.readDraftFile(path) : null;
      files.add(
        BatchUploadDraftFile(
          id: metadata['id'] as String,
          file: PlatformFile(
            name: metadata['name'] as String,
            size: bytes?.length ?? metadata['size'] as int,
            path: path,
            bytes: bytes,
          ),
          status: fileExists ? metadata['status'] as String : 'failed',
          error: fileExists
              ? metadata['error'] as String?
              : 'batch_draft_file_missing',
        ),
      );
    }

    return BatchUploadDraft(
      category: data['category'] as String?,
      subfolder: data['subfolder'] as String?,
      files: files,
    );
  }

  static Future<void> save(BatchUploadDraft draft) {
    if (kIsWeb) {
      _webDrafts[_userId] = draft;
      return Future<void>.value();
    }

    final metadata = {
      'category': draft.category,
      'subfolder': draft.subfolder,
      'files': draft.files
          .map(
            (item) => {
              'id': item.id,
              'name': item.file.name,
              'size': item.file.size,
              'path': item.file.path,
              'status': item.status == 'uploading' ? 'ready' : item.status,
              'error': item.error,
            },
          )
          .toList(),
    };
    final key = _preferenceKey;
    final encoded = jsonEncode(metadata);
    final write = _saveQueue.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, encoded);
    });
    _saveQueue = write.catchError((Object error) {
      debugPrint('Could not write batch upload draft metadata: $error');
    });
    return write;
  }

  static Future<void> removeFile(BatchUploadDraftFile item) async {
    if (kIsWeb) return;
    final path = item.file.path;
    if (path == null) return;
    await file_store.deleteDraftFile(path);
  }

  static Future<Uint8List> _readBytes(PlatformFile file) async {
    if (file.bytes != null) return file.bytes!;
    if (!kIsWeb && file.path != null) {
      return file_store.readDraftFile(file.path!);
    }
    throw StateError('Unable to read ${file.name}; please select it again.');
  }
}
