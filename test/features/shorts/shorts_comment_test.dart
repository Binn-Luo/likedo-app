import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/shorts/data/shorts_comment.dart';

void main() {
  group('ShortsComment.fromMap', () {
    test('maps comment and joined author profile', () {
      final comment = ShortsComment.fromMap({
        'id': 'comment-1',
        'post_id': 'post-1',
        'user_id': 'user-1',
        'content': 'Great video!',
        'created_at': '2026-12-13T10:00:00.000Z',
        'author': {
          'username': 'creator',
          'display_name': 'Creator',
          'avatar_url': 'https://example.com/avatar.png',
        },
      });

      expect(comment.id, 'comment-1');
      expect(comment.postId, 'post-1');
      expect(comment.userId, 'user-1');
      expect(comment.content, 'Great video!');
      expect(comment.username, 'creator');
      expect(comment.displayName, 'Creator');
      expect(comment.avatarUrl, 'https://example.com/avatar.png');
      expect(comment.createdAt.toUtc(), DateTime.utc(2026, 12, 13, 10));
    });

    test('falls back to username when display name is empty', () {
      final comment = ShortsComment.fromMap({
        'id': 'comment-2',
        'post_id': 'post-2',
        'user_id': 'user-2',
        'content': 'Hello',
        'created_at': 'invalid',
        'author': {
          'username': 'guest_creator',
          'display_name': ' ',
        },
      });

      expect(comment.displayName, 'guest_creator');
      expect(comment.avatarUrl, isNull);
      expect(comment.createdAt, DateTime.fromMillisecondsSinceEpoch(0));
    });
  });
}
