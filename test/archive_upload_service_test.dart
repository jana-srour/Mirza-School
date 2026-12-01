import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mirza_school/services/archive_upload_service.dart';

void main() {
  test('resource title uses the filename without its extension', () {
    expect(ArchiveUploadService.titleFromFileName('lesson.mp3'), 'lesson');
    expect(ArchiveUploadService.titleFromFileName('lesson'), 'lesson');
    expect(ArchiveUploadService.titleFromFileName('.lesson'), '.lesson');
  });

  test('retries Archive.org overloads using the same item URL', () async {
    final client = _SequenceClient([503, 200]);
    final waits = <Duration>[];
    final retryAttempts = <int>[];

    final result = await ArchiveUploadService.uploadFile(
      file: PlatformFile(
        name: 'sample.pdf',
        size: 2,
        bytes: Uint8List.fromList([1, 2]),
      ),
      title: 'Sample',
      accessKey: 'access',
      secretKey: 'secret',
      httpClient: client,
      wait: (delay) async => waits.add(delay),
      onRetry: (attempt, _) => retryAttempts.add(attempt),
    );

    expect(result.isSuccess, isTrue);
    expect(client.requestUris, hasLength(2));
    expect(client.requestUris[0], client.requestUris[1]);
    expect(waits, hasLength(1));
    expect(waits.single.inSeconds, inInclusiveRange(15, 30));
    expect(retryAttempts, [2]);
    client.close();
  });

  test('does not retry non-transient upload errors', () async {
    final client = _SequenceClient([400]);
    final waits = <Duration>[];

    final result = await ArchiveUploadService.uploadFile(
      file: PlatformFile(
        name: 'sample.pdf',
        size: 2,
        bytes: Uint8List.fromList([1, 2]),
      ),
      title: 'Sample',
      accessKey: 'access',
      secretKey: 'secret',
      httpClient: client,
      wait: (delay) async => waits.add(delay),
    );

    expect(result.isSuccess, isFalse);
    expect(client.requestUris, hasLength(1));
    expect(waits, isEmpty);
    client.close();
  });
}

class _SequenceClient extends http.BaseClient {
  final List<int> _statuses;
  final List<Uri> requestUris = [];

  _SequenceClient(this._statuses);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    await request.finalize().drain<void>();
    requestUris.add(request.url);
    final statusCode = _statuses.removeAt(0);
    final body = statusCode == 503
        ? '<Error><Code>SlowDown</Code></Error>'
        : '';
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(body)),
      statusCode,
      request: request,
    );
  }
}
