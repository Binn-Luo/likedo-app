class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.isRead,
    required this.createdAt,
    required this.actorName,
    required this.actorUsername,
    required this.actorAvatarUrl,
    required this.postTitle,
    this.postId,
    this.commentId,
  });

  final String id;
  final String kind;
  final bool isRead;
  final DateTime createdAt;
  final String actorName;
  final String actorUsername;
  final String? actorAvatarUrl;
  final String? postId;
  final String? commentId;
  final String? postTitle;

  AppNotification copyWith({bool? isRead}) => AppNotification(
        id: id,
        kind: kind,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
        actorName: actorName,
        actorUsername: actorUsername,
        actorAvatarUrl: actorAvatarUrl,
        postId: postId,
        commentId: commentId,
        postTitle: postTitle,
      );

  factory AppNotification.fromMap(Map<String, dynamic> map) {
    final actor = map['actor'] is Map<String, dynamic>
        ? map['actor'] as Map<String, dynamic>
        : <String, dynamic>{};
    final post = map['post'] is Map<String, dynamic>
        ? map['post'] as Map<String, dynamic>
        : <String, dynamic>{};
    final username = actor['username'] as String? ?? '';
    final displayName = (actor['display_name'] as String?)?.trim();

    return AppNotification(
      id: map['id'] as String,
      kind: map['kind'] as String? ?? 'system',
      isRead: map['is_read'] as bool? ?? false,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      actorName: displayName?.isNotEmpty == true ? displayName! : username,
      actorUsername: username,
      actorAvatarUrl: actor['avatar_url'] as String?,
      postId: map['post_id'] as String?,
      commentId: map['comment_id'] as String?,
      postTitle: post['title'] as String?,
    );
  }
}

/// Maps persisted notification event kinds to the nine Messages categories.
/// Unknown kinds are kept in System so they are never duplicated or hidden.
String notificationCategoryForKind(String kind) {
  if (kind == 'comment' || kind == 'comment_reply') return 'comments';
  if (kind == 'like' || kind == 'save' || kind == 'favorite') return 'likes';
  if (kind == 'follow') return 'followers';
  if (kind == 'mention' || kind == 'post_mention' || kind == 'comment_mention') return 'mentions';
  if (kind.startsWith('live_')) return 'live';
  if (kind.startsWith('shop_') || kind.startsWith('order_') ||
      kind.startsWith('payment_') || kind.startsWith('refund_')) return 'shop';
  if (kind.startsWith('creator_') || kind.startsWith('commission_') ||
      kind.startsWith('payout_')) return 'creator';
  return 'system';
}
