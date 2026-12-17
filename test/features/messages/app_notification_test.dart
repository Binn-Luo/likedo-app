import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/messages/data/app_notification.dart';

void main() {
  group('notificationCategoryForKind', () {
    test('routes each persisted and planned event kind to one category', () {
      expect(notificationCategoryForKind('comment'), 'comments');
      expect(notificationCategoryForKind('comment_reply'), 'comments');
      expect(notificationCategoryForKind('like'), 'likes');
      expect(notificationCategoryForKind('save'), 'likes');
      expect(notificationCategoryForKind('follow'), 'followers');
      expect(notificationCategoryForKind('mention'), 'mentions');
      expect(notificationCategoryForKind('live_invite'), 'live');
      expect(notificationCategoryForKind('order_paid'), 'shop');
      expect(notificationCategoryForKind('payment_succeeded'), 'shop');
      expect(notificationCategoryForKind('creator_review'), 'creator');
      expect(notificationCategoryForKind('system'), 'system');
      expect(notificationCategoryForKind('future_unknown_kind'), 'system');
    });
  });

  group('AppNotification.fromMap', () {
    test('maps an interaction notification and joined actor/post', () {
      final notification = AppNotification.fromMap({
        'id': 'notification-1',
        'kind': 'comment',
        'is_read': false,
        'created_at': '2026-12-13T10:00:00.000Z',
        'post_id': 'post-1',
        'comment_id': 'comment-1',
        'actor': {
          'username': 'creator',
          'display_name': 'Creator',
          'avatar_url': 'https://example.com/avatar.png',
        },
        'post': {'title': 'My video'},
      });

      expect(notification.id, 'notification-1');
      expect(notification.kind, 'comment');
      expect(notification.isRead, isFalse);
      expect(notification.actorName, 'Creator');
      expect(notification.actorUsername, 'creator');
      expect(notification.postTitle, 'My video');
      expect(notification.postId, 'post-1');
      expect(notification.commentId, 'comment-1');
    });

    test('supports system notifications without an actor or post', () {
      final notification = AppNotification.fromMap({
        'id': 'notification-2',
        'kind': 'system',
        'is_read': true,
        'created_at': 'invalid',
      });

      expect(notification.actorName, isEmpty);
      expect(notification.actorAvatarUrl, isNull);
      expect(notification.postTitle, isNull);
      expect(notification.isRead, isTrue);
      expect(notification.createdAt, DateTime.fromMillisecondsSinceEpoch(0));
      expect(notification.copyWith(isRead: false).isRead, isFalse);
    });
  });
}
