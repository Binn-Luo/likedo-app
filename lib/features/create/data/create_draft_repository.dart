import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/config/app_config.dart';

class PostDraft {
  const PostDraft({
    required this.id,
    required this.contentType,
    required this.title,
    required this.description,
    required this.visibility,
    required this.updatedAt,
    this.mediaObjectPath,
    this.mediaMimeType,
    this.mediaSizeBytes,
  });

  final String id;
  final String contentType;
  final String title;
  final String? description;
  final String visibility;
  final DateTime updatedAt;
  final String? mediaObjectPath;
  final String? mediaMimeType;
  final int? mediaSizeBytes;

  factory PostDraft.fromMap(Map<String, dynamic> row) => PostDraft(
        id: row['id'] as String,
        contentType: row['content_type'] as String,
        title: row['title'] as String? ?? '',
        description: row['description'] as String?,
        visibility: row['visibility'] as String? ?? 'public',
        updatedAt: DateTime.parse(row['updated_at'] as String),
        mediaObjectPath: row['media_object_path'] as String?,
        mediaMimeType: row['media_mime_type'] as String?,
        mediaSizeBytes: (row['media_size_bytes'] as num?)?.toInt(),
      );
}

class CreateDraftRepository {
  SupabaseClient get _client => Supabase.instance.client;

  String get _userId {
    final user = AuthService.instance.currentUser;
    if (user == null) throw StateError('Sign in to manage drafts.');
    return user.id;
  }

  Future<List<PostDraft>> fetchDrafts() async {
    if (!AppConfig.supabaseConfigured) return [];
    final rows = await _client
        .from('post_drafts')
        .select()
        .eq('author_id', _userId)
        .order('updated_at', ascending: false)
        .limit(100);
    return rows.map((row) => PostDraft.fromMap(row)).toList(growable: false);
  }

  Future<void> save({
    String? id,
    required String contentType,
    required String title,
    required String description,
    required String visibility,
    XFile? media,
    String? existingMediaPath,
    String? existingMediaMimeType,
    int? existingMediaSizeBytes,
    required String mimeType,
    required int? mediaSizeBytes,
  }) async {
    final userId = _userId;
    String? mediaPath = existingMediaPath;
    String? mediaMime = existingMediaMimeType;
    int? mediaSize = existingMediaSizeBytes;

    if (media != null) {
      final extension = media.name.contains('.')
          ? media.name.split('.').last.toLowerCase()
          : 'bin';
      mediaPath = '$userId/${const Uuid().v4()}.$extension';
      mediaMime = mimeType;
      mediaSize = mediaSizeBytes;
      try {
        await _client.storage.from('post-media').upload(
              mediaPath,
              File(media.path),
              fileOptions: FileOptions(contentType: mimeType, upsert: false),
            );
      } catch (_) {
        rethrow;
      }
    }

    final values = {
      'author_id': userId,
      'content_type': contentType,
      'title': title.trim(),
      'description': description.trim().isEmpty ? null : description.trim(),
      'visibility': visibility,
      'media_object_path': mediaPath,
      'media_mime_type': mediaMime,
      'media_size_bytes': mediaSize,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    try {
      if (id == null) {
        await _client.from('post_drafts').insert(values);
      } else {
        final updated = await _client
            .from('post_drafts')
            .update(values)
            .eq('id', id)
            .eq('author_id', userId)
            .select('id')
            .maybeSingle();
        if (updated == null) {
          throw StateError('Draft no longer exists or is not owned by this account.');
        }
      }
    } catch (_) {
      if (media != null && mediaPath != null) {
        try {
          await _client.storage.from('post-media').remove([mediaPath]);
        } catch (_) {}
      }
      rethrow;
    }

    if (media != null && existingMediaPath != null && existingMediaPath != mediaPath) {
      try {
        await _client.storage.from('post-media').remove([existingMediaPath]);
      } catch (_) {
        // Orphan cleanup is best-effort; storage lifecycle cleanup can reconcile it.
      }
    }
  }

  Future<void> delete(PostDraft draft) async {
    final userId = _userId;
    await _client.from('post_drafts').delete().eq('id', draft.id).eq('author_id', userId);
    if (draft.mediaObjectPath != null) {
      try {
        await _client.storage.from('post-media').remove([draft.mediaObjectPath!]);
      } catch (_) {
        // The private draft row is removed; stale storage objects need later cleanup.
      }
    }
  }

  Future<void> removeAfterPublish(
    String id, {
    String? keepMediaPath,
  }) async {
    final userId = _userId;
    final row = await _client
        .from('post_drafts')
        .select('media_object_path')
        .eq('id', id)
        .eq('author_id', userId)
        .maybeSingle();
    await _client
        .from('post_drafts')
        .delete()
        .eq('id', id)
        .eq('author_id', userId);
    final oldPath = row?['media_object_path'] as String?;
    if (oldPath != null && oldPath != keepMediaPath) {
      try {
        await _client.storage.from('post-media').remove([oldPath]);
      } catch (_) {
        // Draft deletion must not roll back an already-published post.
      }
    }
  }
}
