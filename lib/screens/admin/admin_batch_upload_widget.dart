import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../localization/app_strings.dart';
import '../../services/archive_upload_service.dart';
import '../../services/batch_upload_draft_store.dart';

class AdminBatchUploadWidget extends StatefulWidget {
  final List<String> categories;
  final List<String> Function(String category) subfoldersForCategory;
  final VoidCallback onConfigureArchiveKeys;
  final VoidCallback onPublished;

  const AdminBatchUploadWidget({
    super.key,
    required this.categories,
    required this.subfoldersForCategory,
    required this.onConfigureArchiveKeys,
    required this.onPublished,
  });

  @override
  State<AdminBatchUploadWidget> createState() => _AdminBatchUploadWidgetState();
}

class _AdminBatchUploadWidgetState extends State<AdminBatchUploadWidget>
    with AutomaticKeepAliveClientMixin<AdminBatchUploadWidget> {
  @override
  bool get wantKeepAlive => true;
  static const _interUploadPause = Duration(minutes: 2, seconds: 30);
  static const _supportedExtensions = [
    'pdf',
    'mp3',
    'm4a',
    'wav',
    'aac',
    'ogg',
    'mp4',
    'mov',
    'mkv',
    'webm',
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
  ];

  final List<_BatchUploadItem> _files = [];
  String? _selectedCategory;
  String? _selectedSubfolder;
  bool _isUploading = false;
  bool _isWaitingBetweenUploads = false;
  bool _isRestoringDraft = true;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreDraft());
  }

  Future<void> _restoreDraft() async {
    try {
      final draft = await BatchUploadDraftStore.load();
      if (!mounted) return;
      setState(() {
        _selectedCategory = draft.category;
        _selectedSubfolder = draft.subfolder;
        _files.addAll(
          draft.files.map(
            (saved) => _BatchUploadItem(
              id: saved.id,
              file: saved.file,
              status: _statusFromName(saved.status),
              error: saved.error == 'batch_draft_file_missing'
                  ? AppStrings.of(context).text('batch_draft_file_missing')
                  : saved.error,
            ),
          ),
        );
      });
    } catch (error) {
      debugPrint('Could not restore batch upload draft: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppStrings.of(context).text('batch_draft_restore_error'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isRestoringDraft = false);
    }
  }

  Future<bool> _persistDraft() async {
    try {
      await BatchUploadDraftStore.save(
        BatchUploadDraft(
          category: _selectedCategory,
          subfolder: _selectedSubfolder,
          files: _files
              .map(
                (item) => BatchUploadDraftFile(
                  id: item.id,
                  file: item.file,
                  status: item.status.name,
                  error: item.error,
                ),
              )
              .toList(),
        ),
      );
      return true;
    } catch (error) {
      debugPrint('Could not save batch upload draft: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppStrings.of(context)
                  .text('batch_draft_save_error')
                  .replaceAll('{error}', error.toString()),
            ),
          ),
        );
      }
      return false;
    }
  }

  _BatchUploadStatus _statusFromName(String name) => switch (name) {
    'uploading' => _BatchUploadStatus.ready,
    'published' => _BatchUploadStatus.published,
    'failed' => _BatchUploadStatus.failed,
    _ => _BatchUploadStatus.ready,
  };

  Future<void> _pickFiles() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: _supportedExtensions,
        allowMultiple: true,
        withData: true,
      );
      if (result == null || result.files.isEmpty || !mounted) return;
      final storedFiles = <_BatchUploadItem>[];
      for (final file in result.files) {
        final saved = await BatchUploadDraftStore.storeFile(file);
        storedFiles.add(_BatchUploadItem(id: saved.id, file: saved.file));
      }
      if (!mounted) return;
      setState(() {
        _files.addAll(storedFiles);
      });
      await _persistDraft();
    } catch (error) {
      debugPrint('Batch file selection failed: $error');
      if (mounted) {
        final strings = AppStrings.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              strings
                  .text('batch_picker_error')
                  .replaceAll('{error}', error.toString()),
            ),
          ),
        );
      }
    }
  }

  Future<void> _uploadBatch() async {
    final strings = AppStrings.of(context);
    final category = _selectedCategory;
    final pendingFiles = _files
        .where((item) => item.status != _BatchUploadStatus.published)
        .toList();
    if (pendingFiles.isEmpty) return;
    if (category == null || !widget.categories.contains(category)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.text('batch_select_category'))),
      );
      return;
    }

    bool hasCredentials;
    try {
      hasCredentials = await ArchiveUploadService.hasCredentials();
    } catch (error) {
      debugPrint('Could not check Archive.org credentials: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              strings
                  .text('batch_keys_check_error')
                  .replaceAll('{error}', error.toString()),
            ),
          ),
        );
      }
      return;
    }
    if (!mounted) return;
    if (!hasCredentials) {
      widget.onConfigureArchiveKeys();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.text('batch_keys_required'))),
      );
      return;
    }

    final subfolder =
        widget.subfoldersForCategory(category).contains(_selectedSubfolder)
        ? _selectedSubfolder
        : null;
    setState(() => _isUploading = true);
    await _persistDraft();
    var succeeded = 0;
    try {
      for (var index = 0; index < pendingFiles.length; index++) {
        final item = pendingFiles[index];
        if (!mounted) return;
        setState(() {
          item.status = _BatchUploadStatus.uploading;
          item.progress = 0;
          item.error = null;
        });
        await _persistDraft();

        try {
          final file = item.file;
          final title = ArchiveUploadService.titleFromFileName(file.name);
          final fileType = ArchiveUploadService.getMediaTypeInfo(
            file.extension ?? '',
          )['appType']!;
          final result = await ArchiveUploadService.uploadFile(
            file: file,
            title: title,
            category: category,
            onRetry: (attempt, delay) {
              if (!mounted) return;
              setState(() {
                item.error = strings
                    .text('batch_retry_wait')
                    .replaceAll('{attempt}', '$attempt')
                    .replaceAll('{seconds}', '${delay.inSeconds}');
              });
              unawaited(_persistDraft().then<void>((_) {}));
            },
            onProgress: (progress, _, _) {
              if (!mounted) return;
              setState(() => item.progress = progress);
            },
          );
          if (!result.isSuccess || result.directUrl == null) {
            throw StateError(result.errorMessage ?? 'Upload failed.');
          }

          await Supabase.instance.client.from('resources').insert({
            'title': title,
            'type': fileType,
            'description': null,
            'archive_url': result.directUrl,
            'text_content': null,
            'attachments': <Map<String, dynamic>>[],
            'cover_image_url': null,
            'cover_image_hidden': false,
            'category': category,
            'subfolder': subfolder ?? '',
          });
          if (!mounted) return;
          setState(() {
            item.status = _BatchUploadStatus.published;
            item.progress = 1;
            item.error = null;
          });
          succeeded++;
          await _persistDraft();
        } catch (error) {
          debugPrint('Batch upload failed for ${item.file.name}: $error');
          if (!mounted) return;
          setState(() {
            item.status = _BatchUploadStatus.failed;
            item.error = strings
                .text('batch_file_error')
                .replaceAll('{error}', error.toString());
          });
          await _persistDraft();
        }

        if (index < pendingFiles.length - 1) {
          if (!mounted) return;
          setState(() => _isWaitingBetweenUploads = true);
          await Future.delayed(_interUploadPause);
          if (!mounted) return;
          setState(() => _isWaitingBetweenUploads = false);
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
          _isWaitingBetweenUploads = false;
        });
      }
    }

    if (!mounted) return;
    if (succeeded > 0) widget.onPublished();
    final failed = pendingFiles.length - succeeded;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          failed == 0
              ? strings
                    .text('batch_upload_success')
                    .replaceAll('{success}', '$succeeded')
              : strings
                    .text('batch_upload_partial')
                    .replaceAll('{success}', '$succeeded')
                    .replaceAll('{failed}', '$failed'),
        ),
        backgroundColor: failed == 0 ? null : Colors.red.shade800,
      ),
    );
  }

  Future<void> _removeFile(int index) async {
    final item = _files[index];
    setState(() => _files.removeAt(index));
    if (!await _persistDraft()) return;
    try {
      await BatchUploadDraftStore.removeFile(
        BatchUploadDraftFile(
          id: item.id,
          file: item.file,
          status: item.status.name,
          error: item.error,
        ),
      );
    } catch (error) {
      debugPrint('Could not remove saved batch file: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    const accent = Color(0xFFF59E0B);
    const deepEmerald = Color(0xFF0F172A);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isCompact = MediaQuery.sizeOf(context).width < 600;
    final strings = AppStrings.of(context);
    final category = widget.categories.contains(_selectedCategory)
        ? _selectedCategory
        : null;
    final subfolders = category == null
        ? const <String>[]
        : widget.subfoldersForCategory(category);
    final selectedSubfolder = subfolders.contains(_selectedSubfolder)
        ? _selectedSubfolder
        : null;
    final activeUploads = _files.where(
      (item) => item.status == _BatchUploadStatus.uploading,
    );
    final hasPendingFiles = _files.any(
      (item) => item.status != _BatchUploadStatus.published,
    );
    final categoryField = DropdownButtonFormField<String>(
      initialValue: category,
      decoration: InputDecoration(
        labelText: strings.text('batch_category'),
        border: const OutlineInputBorder(),
      ),
      items: widget.categories
          .map((value) => DropdownMenuItem(value: value, child: Text(value)))
          .toList(),
      onChanged: _isUploading || _isRestoringDraft
          ? null
          : (value) {
              setState(() {
                _selectedCategory = value;
                _selectedSubfolder = null;
              });
              unawaited(_persistDraft().then<void>((_) {}));
            },
    );
    final subfolderField = subfolders.isEmpty
        ? null
        : DropdownButtonFormField<String>(
            initialValue: selectedSubfolder,
            decoration: InputDecoration(
              labelText: strings.text('batch_subfolder'),
              border: const OutlineInputBorder(),
            ),
            items: [
              DropdownMenuItem<String>(
                value: null,
                child: Text(strings.text('batch_no_subfolder')),
              ),
              ...subfolders.map(
                (value) => DropdownMenuItem(value: value, child: Text(value)),
              ),
            ],
            onChanged: _isUploading || _isRestoringDraft
                ? null
                : (value) {
                    setState(() => _selectedSubfolder = value);
                    unawaited(_persistDraft().then<void>((_) {}));
                  },
          );
    final metadataFields = subfolderField == null
        ? categoryField
        : isCompact
        ? Column(
            children: [
              categoryField,
              const SizedBox(height: 10),
              subfolderField,
            ],
          )
        : Row(
            children: [
              Expanded(child: categoryField),
              const SizedBox(width: 10),
              Expanded(child: subfolderField),
            ],
          );

    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: accent.withValues(alpha: 0.45)),
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [const Color(0xFF1E293B), deepEmerald]
                : [Colors.white, const Color(0xFFF8FAFC)],
          ),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: deepEmerald.withValues(alpha: 0.15),
                    border: Border.all(color: accent, width: 1.3),
                  ),
                  child: const Icon(Icons.library_add, color: accent, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.text('batch_upload_title'),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        strings.text('batch_upload_desc'),
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            metadataFields,
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: accent,
                side: BorderSide(color: accent.withValues(alpha: 0.7)),
              ),
              onPressed: _isUploading || _isRestoringDraft ? null : _pickFiles,
              icon: const Icon(Icons.attach_file),
              label: Text(strings.text('batch_choose_files')),
            ),
            if (_files.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (var index = 0; index < _files.length; index++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    _files[index].status == _BatchUploadStatus.published
                        ? Icons.check_circle
                        : _files[index].status == _BatchUploadStatus.failed
                        ? Icons.error_outline
                        : Icons.insert_drive_file_outlined,
                    color: _files[index].status == _BatchUploadStatus.published
                        ? Colors.green
                        : _files[index].status == _BatchUploadStatus.failed
                        ? Colors.red
                        : accent,
                  ),
                  title: Text(
                    _files[index].file.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: _files[index].error == null
                      ? Text(
                          '${strings.text(_statusKey(_files[index].status))} • ${_formatSize(_files[index].file.size)}',
                        )
                      : Text(
                          _files[index].error!,
                          style: const TextStyle(color: Colors.red),
                        ),
                  trailing: IconButton(
                    tooltip: strings.text('batch_remove_file'),
                    onPressed: _isUploading ? null : () => _removeFile(index),
                    icon: const Icon(Icons.close),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              if (_isUploading)
                LinearProgressIndicator(
                  value: activeUploads.isEmpty
                      ? null
                      : activeUploads.first.progress,
                  color: accent,
                  backgroundColor: isDark ? Colors.white12 : Colors.black12,
                ),
              if (_isWaitingBetweenUploads)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          strings.text('batch_upload_pause'),
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: deepEmerald,
                    foregroundColor: accent,
                    side: const BorderSide(color: accent),
                  ),
                  onPressed:
                      _isUploading || _isRestoringDraft || !hasPendingFiles
                      ? null
                      : _uploadBatch,
                  icon: _isUploading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: accent,
                          ),
                        )
                      : const Icon(Icons.cloud_upload_outlined),
                  label: Text(
                    _isUploading
                        ? strings.text('batch_uploading')
                        : strings.text('batch_upload'),
                  ),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: accent),
                  onPressed: _isUploading
                      ? null
                      : widget.onConfigureArchiveKeys,
                  icon: const Icon(Icons.vpn_key_outlined),
                  label: Text(strings.text('batch_archive_keys')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _statusKey(_BatchUploadStatus status) => switch (status) {
    _BatchUploadStatus.ready => 'batch_ready',
    _BatchUploadStatus.uploading => 'batch_publishing',
    _BatchUploadStatus.published => 'batch_published',
    _BatchUploadStatus.failed => 'batch_failed',
  };

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

enum _BatchUploadStatus { ready, uploading, published, failed }

class _BatchUploadItem {
  final String id;
  final PlatformFile file;
  _BatchUploadStatus status;
  String? error;
  double progress = 0;

  _BatchUploadItem({
    required this.id,
    required this.file,
    this.status = _BatchUploadStatus.ready,
    this.error,
  });
}
