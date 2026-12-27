import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/create/data/create_draft_repository.dart';

void main() {
  group('PostDraft', () {
    test('maps the optional content category', () {
      final draft = PostDraft.fromMap({
        'id': 'draft-category',
        'content_type': 'video',
        'title': 'Travel diary',
        'description': null,
        'visibility': 'public',
        'category': 'travel',
        'updated_at': '2026-12-18T08:30:00.000Z',
      });

      expect(draft.category, 'travel');
    });

    test('maps saved content and private media metadata', () {
      final draft = PostDraft.fromMap({
        'id': 'draft-1',
        'content_type': 'image_text',
        'title': 'A draft title',
        'description': 'Draft body',
        'visibility': 'private',
        'updated_at': '2026-12-16T08:30:00.000Z',
        'media_object_path': 'user-1/media.jpg',
        'media_mime_type': 'image/jpeg',
        'media_size_bytes': 1024,
      });

      expect(draft.id, 'draft-1');
      expect(draft.contentType, 'image_text');
      expect(draft.title, 'A draft title');
      expect(draft.description, 'Draft body');
      expect(draft.visibility, 'private');
      expect(draft.mediaObjectPath, 'user-1/media.jpg');
      expect(draft.mediaMimeType, 'image/jpeg');
      expect(draft.mediaSizeBytes, 1024);
      expect(draft.mediaItems, hasLength(1));
      expect(draft.mediaItems.single.objectPath, 'user-1/media.jpg');
      expect(draft.mediaItems.single.isPrimary, isTrue);
      expect(draft.updatedAt.isUtc, isTrue);
    });

    test('maps ordered multi-image draft media and primary cover', () {
      final draft = PostDraft.fromMap({
        'id': 'draft-3',
        'content_type': 'image_text',
        'title': 'Photo story',
        'description': 'Several moments',
        'visibility': 'public',
        'updated_at': '2026-12-16T08:30:00.000Z',
        'media_object_path': 'user-1/cover.jpg',
        'media_mime_type': 'image/jpeg',
        'media_size_bytes': 2048,
        'media': [
          {
            'object_path': 'user-1/second.jpg',
            'mime_type': 'image/jpeg',
            'file_size_bytes': 1024,
            'sort_order': 1,
            'is_primary': false,
          },
          {
            'object_path': 'user-1/cover.jpg',
            'mime_type': 'image/jpeg',
            'file_size_bytes': 2048,
            'sort_order': 0,
            'is_primary': true,
          },
        ],
      });

      expect(draft.mediaItems, hasLength(2));
      expect(draft.mediaItems.first.objectPath, 'user-1/cover.jpg');
      expect(draft.mediaItems.first.isPrimary, isTrue);
      expect(draft.mediaItems.last.objectPath, 'user-1/second.jpg');
      expect(draft.mediaItems.last.sortOrder, 1);
      expect(draft.mediaItems.every((item) => item.isUploaded), isTrue);
    });

    test('recognizes a draft media upload interrupted before finalization', () {
      final draft = PostDraft.fromMap({
        'id': 'draft-pending',
        'content_type': 'image_text',
        'title': 'Interrupted upload',
        'description': null,
        'visibility': 'private',
        'updated_at': '2026-12-27T08:30:00.000Z',
        'media_object_path': 'user-1/pending.jpg',
        'media_mime_type': 'image/jpeg',
        'media_size_bytes': 1024,
        'media': [
          {
            'object_path': 'user-1/pending.jpg',
            'mime_type': 'image/jpeg',
            'file_size_bytes': 1024,
            'sort_order': 0,
            'is_primary': true,
            'upload_state': 'pending',
          },
        ],
      });

      expect(draft.mediaItems.single.isUploaded, isFalse);
      expect(draft.mediaItems.single.uploadState, 'pending');
    });

    test('maps a completed publish receipt without exposing it as an active draft', () {
      final draft = PostDraft.fromMap({
        'id': 'draft-published',
        'content_type': 'text',
        'title': 'Already published',
        'description': 'Post body',
        'visibility': 'public',
        'updated_at': '2026-12-27T08:30:00.000Z',
        'published_post_id': 'post-123',
        'published_at': '2026-12-27T08:31:00.000Z',
      });

      expect(draft.publishedAt, DateTime.parse('2026-12-27T08:31:00.000Z'));
    });

    test('supports text-only drafts without media', () {
      final draft = PostDraft.fromMap({
        'id': 'draft-2',
        'content_type': 'text',
        'title': '',
        'description': 'Text-only draft',
        'visibility': 'public',
        'updated_at': '2026-12-16T08:30:00.000Z',
        'media_object_path': null,
        'media_mime_type': null,
        'media_size_bytes': null,
      });

      expect(draft.mediaObjectPath, isNull);
      expect(draft.mediaMimeType, isNull);
      expect(draft.mediaSizeBytes, isNull);
    });
  });
}
