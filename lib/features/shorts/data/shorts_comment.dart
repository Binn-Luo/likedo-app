class ShortsComment {
  const ShortsComment({
    required this.id,
    required this.postId,
    required this.userId,
    required this.content,
    required this.createdAt,
    required this.username,
    required this.displayName,
    required this.avatarUrl,
  });

  final String id;
  final String postId;
  final String userId;
  final String content;
  final DateTime createdAt;
  final String username;
  final String displayName;
  final String? avatarUrl;

  factory ShortsComment.fromMap(Map<String, dynamic> map) {
    final author = map['author'] is Map<String, dynamic>
        ? map['author'] as Map<String, dynamic>
        : <String, dynamic>{};
    final username = author['username'] as String? ?? '';
    final displayName = (author['display_name'] as String?)?.trim();

    return ShortsComment(
      id: map['id'] as String,
      postId: map['post_id'] as String,
      userId: map['user_id'] as String,
      content: map['content'] as String? ?? '',
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      username: username,
      displayName: displayName?.isNotEmpty == true ? displayName! : username,
      avatarUrl: author['avatar_url'] as String?,
    );
  }
}
