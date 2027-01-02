import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/config/app_config.dart';
import 'media_upload_policy.dart';

class PostDraftMedia {
  const PostDraftMedia({
    required this.objectPath,
    required this.mimeType,
    required this.fileSizeBytes,
    required this.sortOrder,
    required this.isPrimary,
    this.uploadState = 'uploaded',
  });

  final String objectPath;
  final String mimeType;
  final int fileSizeBytes;
  final int sortOrder;
  final bool isPrimary;
  final String uploadState;

  bool get isUploaded => uploadState == 'uploaded';

  factory PostDraftMedia.fromMap(Map<String, dynamic> row) => PostDraftMedia(
        objectPath: row['object_path'] as String,
        mimeType: row['mime_type'] as String,
        fileSizeBytes: (row['file_size_bytes'] as num).toInt(),
        sortOrder: (row['sort_order'] as num?)?.toInt() ?? 0,
        isPrimary: row['is_primary'] as bool? ?? false,
        uploadState: row['upload_state'] as String? ?? 'uploaded',
      );
}

class PostDraft {
  const PostDraft({
    required this.id,
    required this.contentType,
    required this.title,
    required this.description,
    required this.visibility,
    required this.updatedAt,
    this.category,
    this.mediaObjectPath,
    this.mediaMimeType,
    this.mediaSizeBytes,
    this.mediaItems = const [],
    this.publishedAt,
  });

  final String id;
  final String contentType;
  final String title;
  final String? description;
  final String visibility;
  final DateTime updatedAt;
  final String? category;
  final String? mediaObjectPath;
  final String? mediaMimeType;
  final int? mediaSizeBytes;
  final List<PostDraftMedia> mediaItems;
  final DateTime? publishedAt;

  factory PostDraft.fromMap(Map<String, dynamic> row) {
    final mediaRows = (row['media'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PostDraftMedia.fromMap)
        .toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final legacyPath = row['media_object_path'] as String?;
    if (mediaRows.isEmpty &&
        legacyPath != null &&
        row['media_mime_type'] is String &&
        row['media_size_bytes'] is num) {
      mediaRows.add(PostDraftMedia(
        objectPath: legacyPath,
        mimeType: row['media_mime_type'] as String,
        fileSizeBytes: (row['media_size_bytes'] as num).toInt(),
        sortOrder: 0,
        isPrimary: true,
        uploadState: 'uploaded',
      ));
    }
    return PostDraft(
      id: row['id'] as String,
      contentType: row['content_type'] as String,
      title: row['title'] as String? ?? '',
      description: row['description'] as String?,
      visibility: row['visibility'] as String? ?? 'public',
      category: row['category'] as String?,
      updatedAt: DateTime.parse(row['updated_at'] as String),
      publishedAt: row['published_at'] == null
          ? null
          : DateTime.parse(row['published_at'] as String),
      mediaObjectPath: legacyPath,
      mediaMimeType: row['media_mime_type'] as String?,
      mediaSizeBytes: (row['media_size_bytes'] as num?)?.toInt(),
      mediaItems: List.unmodifiable(mediaRows),
    );
  }
}

class CreateDraftRepository {
  SupabaseClient get _client => Supabase.instance.client;

  void _ensureSameUser(AuthSessionSnapshot expectedSession) {
    if (!AuthService.instance.isCurrentSession(expectedSession)) {
      throw StateError('The signed-in account changed while managing this draft.');
    }
  }

  Future<List<PostDraft>> fetchDrafts() async {
    if (!AppConfig.supabaseConfigured) return [];
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (userId == null) throw StateError('Sign in to manage drafts.');
    // Reconcile uploads that may have completed just before process death,
    // and discard stale pending receipts only after the server-side grace period.
    await _client.rpc('recover_post_draft_media_uploads');
    _ensureSameUser(session);
    final rows = await _client
        .from('post_drafts')
        .select('*, media:post_draft_media(object_path, mime_type, file_size_bytes, sort_order, is_primary, upload_state)')
        .eq('author_id', userId)
        .order('updated_at', ascending: false)
        .limit(100);
    _ensureSameUser(session);
    return rows.map((row) => PostDraft.fromMap(row)).toList(growable: false);
  }

  Future<String> save({
    String? id,
    AuthSessionSnapshot? expectedSession,
    required String contentType,
    required String title,
    required String description,
    required String visibility,
    String? category,
    bool includeNullCategory = false,
    XFile? media,
    List<XFile> images = const [],
    String? existingMediaPath,
    List<PostDraftMedia> existingMediaItems = const [],
    String? existingMediaMimeType,
    int? existingMediaSizeBytes,
    required String mimeType,
    required int? mediaSizeBytes,
  }) async {
    final session = expectedSession ?? AuthService.instance.sessionSnapshot;
    _ensureSameUser(session);
    final userId = session.userId;
    if (userId == null) throw StateError('Sign in to manage drafts.');
    final uploadedPaths = <String>[];
    final stagedUploads = <({String path, File file, String mimeType})>[];
    final insertedMediaIds = <String>[];
    String? createdDraftId;
    final newMedia = <Map<String, dynamic>>[];

    try {
      if (images.length > 10) {
        throw StateError('Image posts can contain at most 10 images.');
      }
      if (images.isNotEmpty) {
        for (var index = 0; index < images.length; index++) {
          final image = images[index];
          final extension = image.name.contains('.')
              ? image.name.split('.').last.toLowerCase()
              : 'jpg';
          final path = '$userId/${const Uuid().v4()}.$extension';
          final detectedMime = _imageMime(image);
          final size = await File(image.path).length();
          _ensureSameUser(session);
          if (size <= 0 || size > 45 * 1024 * 1024) {
            throw StateError('Selected image is empty or exceeds 45 MB.');
          }
          stagedUploads.add((path: path, file: File(image.path), mimeType: detectedMime));
          newMedia.add({
            'object_path': path,
            'upload_state': 'pending',
            'mime_type': detectedMime,
            'file_size_bytes': size,
            'sort_order': index,
            'is_primary': index == 0,
          });
        }
      } else if (media != null) {
        final detectedMime = MediaUploadPolicy.mimeTypeFor(
          fileName: media.name,
          declaredMimeType: mimeType,
          isVideo: contentType == 'short_video' || contentType == 'video',
          isAudio: contentType == 'audio',
        );
        if (detectedMime == null) {
          throw StateError('Unsupported media format for this post type.');
        }
        final extension = media.name.contains('.')
            ? media.name.split('.').last.toLowerCase()
            : '';
        final path = '$userId/${const Uuid().v4()}.$extension';
        final actualSize = await File(media.path).length();
        _ensureSameUser(session);
        final size = mediaSizeBytes ?? actualSize;
        if (actualSize <= 0 ||
            actualSize > MediaUploadPolicy.maxFileSizeBytes ||
            size != actualSize) {
          throw StateError('Selected media is empty, exceeds 45 MB, or has inconsistent size metadata.');
        }
        stagedUploads.add((path: path, file: File(media.path), mimeType: detectedMime));
        newMedia.add({
          'object_path': path,
          'upload_state': 'pending',
          'mime_type': detectedMime,
          'file_size_bytes': actualSize,
          'sort_order': 0,
          'is_primary': true,
        });
      } else if (existingMediaItems.isNotEmpty) {
        for (final item in existingMediaItems.where((item) => item.isUploaded)) {
          newMedia.add({
            'object_path': item.objectPath,
            'mime_type': item.mimeType,
            'file_size_bytes': item.fileSizeBytes,
            'sort_order': item.sortOrder,
            'is_primary': item.isPrimary,
            'upload_state': item.uploadState,
          });
        }
      } else if (existingMediaPath != null &&
          existingMediaMimeType != null &&
          existingMediaSizeBytes != null &&
          !existingMediaItems.any((item) => !item.isUploaded)) {
        newMedia.add({
          'object_path': existingMediaPath,
          'mime_type': existingMediaMimeType,
          'file_size_bytes': existingMediaSizeBytes,
          'sort_order': 0,
          'is_primary': true,
        });
      }

      final first = newMedia.isEmpty ? null : newMedia.first;
      final values = {
        'author_id': userId,
        'content_type': contentType,
        'title': title.trim(),
        'description': description.trim().isEmpty ? null : description.trim(),
        'visibility': visibility,
        if (category != null || includeNullCategory) 'category': category,
        'media_object_path': first?['object_path'],
        'media_mime_type': first?['mime_type'],
        'media_size_bytes': first?['file_size_bytes'],
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };

      String draftId;
      final oldRows = id == null
          ? <Map<String, dynamic>>[]
          : await _client
              .from('post_draft_media')
              .select('id, object_path')
              .eq('draft_id', id)
              .eq('author_id', userId);
      _ensureSameUser(session);
      if (id == null) {
        final inserted = await _client
            .from('post_drafts')
            .insert(values)
            .select('id')
            .single();
        _ensureSameUser(session);
        draftId = inserted['id'] as String;
        createdDraftId = draftId;
      } else {
        final existing = await _client
            .from('post_drafts')
            .select('id')
            .eq('id', id)
            .eq('author_id', userId)
            .maybeSingle();
        _ensureSameUser(session);
        if (existing == null) {
          throw StateError('Draft no longer exists or is not owned by this account.');
        }
        draftId = id;
      }

      if (newMedia.isNotEmpty) {
        final insertedMedia = await _client
            .from('post_draft_media')
            .insert(newMedia
                .map((item) => {...item, 'draft_id': draftId, 'author_id': userId})
                .toList(growable: false))
            .select('id');
        _ensureSameUser(session);
        insertedMediaIds.addAll(
          insertedMedia.map((row) => row['id'] as String),
        );
      }

      // Commit durable pending rows before starting any Storage transfer.
      // A process death leaves a recoverable draft-media row, not an orphan.
      for (final upload in stagedUploads) {
        _ensureSameUser(session);
        await _client.storage.from('post-media').upload(
              upload.path,
              upload.file,
              fileOptions: FileOptions(
                contentType: upload.mimeType,
                upsert: false,
              ),
            );
        _ensureSameUser(session);
        uploadedPaths.add(upload.path);
        final marked = await _client
            .from('post_draft_media')
            .update({'upload_state': 'uploaded'})
            .eq('draft_id', draftId)
            .eq('author_id', userId)
            .eq('object_path', upload.path)
            .select('id')
            .maybeSingle();
        _ensureSameUser(session);
        if (marked == null) {
          throw StateError('Uploaded media could not be finalized in the draft.');
        }
      }

      if (id != null) {
        final updated = await _client
            .from('post_drafts')
            .update(values)
            .eq('id', id)
            .eq('author_id', userId)
            .select('id')
            .maybeSingle();
        _ensureSameUser(session);
        if (updated == null) {
          throw StateError('Draft no longer exists or is not owned by this account.');
        }
      }

      final oldIds = oldRows.map((row) => row['id'] as String).toList();
      final oldPaths = oldRows
          .map((row) => row['object_path'] as String)
          .where((path) => !newMedia.any((item) => item['object_path'] == path))
          .toList(growable: false);
      var oldRowsRemoved = oldIds.isEmpty;
      if (oldIds.isNotEmpty) {
        try {
          await _client
              .from('post_draft_media')
              .delete()
              .eq('draft_id', draftId)
              .eq('author_id', userId)
              .inFilter('id', oldIds);
          _ensureSameUser(session);
          oldRowsRemoved = true;
        } catch (_) {
          // Keep the old rows and objects if replacement cleanup is incomplete.
        }
      }
      if (oldRowsRemoved && oldPaths.isNotEmpty) {
        try {
          await _client.storage.from('post-media').remove(oldPaths);
        } catch (_) {}
      }
      return draftId;
    } catch (_) {
      if (AuthService.instance.isCurrentSession(session) && insertedMediaIds.isNotEmpty) {
        try {
          await _client
              .from('post_draft_media')
              .delete()
              .eq('author_id', userId)
              .inFilter('id', insertedMediaIds);
        } catch (_) {}
      }
      if (AuthService.instance.isCurrentSession(session) && createdDraftId != null) {
        try {
          await _client
              .from('post_drafts')
              .delete()
              .eq('id', createdDraftId)
              .eq('author_id', userId);
        } catch (_) {}
      }
      if (AuthService.instance.isCurrentSession(session) && uploadedPaths.isNotEmpty) {
        try {
          await _client.storage.from('post-media').remove(uploadedPaths);
        } catch (_) {}
      }
      rethrow;
    }
  }

  String _imageMime(XFile image) {
    final extension = image.name.split('.').last.toLowerCase();
    const types = {
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'webp': 'image/webp',
      'heic': 'image/heic',
    };
    final value = types[extension];
    if (value == null) throw StateError('Unsupported image format.');
    return value;
  }

  Future<void> delete(PostDraft draft) async {
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (userId == null) throw StateError('Sign in to manage drafts.');
    await _client.from('post_drafts').delete().eq('id', draft.id).eq('author_id', userId);
    _ensureSameUser(session);
    final paths = draft.mediaItems.map((item) => item.objectPath).toList();
    if (paths.isEmpty && draft.mediaObjectPath != null) paths.add(draft.mediaObjectPath!);
    if (paths.isNotEmpty) {
      try {
        await _client.storage.from('post-media').remove(paths);
      } catch (_) {}
      _ensureSameUser(session);
    }
  }

  Future<void> removeAfterPublish(
    String id, {
    List<String> keepMediaPaths = const [],
  }) async {
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (userId == null) throw StateError('Sign in to manage drafts.');
    final rows = await _client
        .from('post_draft_media')
        .select('object_path')
        .eq('draft_id', id)
        .eq('author_id', userId);
    _ensureSameUser(session);
    final oldPaths = rows.map((row) => row['object_path'] as String).toList();
    if (oldPaths.isEmpty) {
      final legacy = await _client
          .from('post_drafts')
          .select('media_object_path')
          .eq('id', id)
          .eq('author_id', userId)
          .maybeSingle();
      _ensureSameUser(session);
      final path = legacy?['media_object_path'] as String?;
      if (path != null) oldPaths.add(path);
    }
    await _client.from('post_drafts').delete().eq('id', id).eq('author_id', userId);
    _ensureSameUser(session);
    final cleanup = oldPaths.where((path) => !keepMediaPaths.contains(path)).toList();
    if (cleanup.isNotEmpty) {
      try {
        await _client.storage.from('post-media').remove(cleanup);
      } catch (_) {}
      _ensureSameUser(session);
    }
  }
}
