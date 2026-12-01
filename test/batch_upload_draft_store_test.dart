import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mirza_school/services/batch_upload_draft_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory supportDirectory;

  setUpAll(() async {
    supportDirectory = await Directory.systemTemp.createTemp(
      'batch_upload_draft_test_',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => supportDirectory.path,
        );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    await supportDirectory.delete(recursive: true);
  });

  test('restores selected files and metadata from the saved draft', () async {
    final storedFile = await BatchUploadDraftStore.storeFile(
      PlatformFile(
        name: 'lesson.pdf',
        size: 3,
        bytes: Uint8List.fromList([1, 2, 3]),
      ),
    );
    await BatchUploadDraftStore.save(
      BatchUploadDraft(
        category: 'Books',
        subfolder: 'Lessons',
        files: [
          BatchUploadDraftFile(
            id: storedFile.id,
            file: storedFile.file,
            status: 'uploading',
          ),
        ],
      ),
    );

    final restored = await BatchUploadDraftStore.load();

    expect(restored.category, 'Books');
    expect(restored.subfolder, 'Lessons');
    expect(restored.files, hasLength(1));
    expect(restored.files.single.file.name, 'lesson.pdf');
    expect(restored.files.single.file.bytes, [1, 2, 3]);
    expect(restored.files.single.status, 'ready');
    await BatchUploadDraftStore.removeFile(restored.files.single);
  });
}
