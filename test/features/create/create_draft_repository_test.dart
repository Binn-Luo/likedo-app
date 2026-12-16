import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/create/data/create_draft_repository.dart';

void main() {
  group('PostDraft', () {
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
      expect(draft.updatedAt.isUtc, isTrue);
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
