int _normalizedCount(Object? value) {
  if (value is num) return value.isFinite ? value.toInt() : 0;
  if (value is! String) return 0;

  final normalized = value.trim();
  if (normalized.isEmpty) return 0;
  final integer = int.tryParse(normalized);
  if (integer != null) return integer;
  final decimal = double.tryParse(normalized);
  return decimal != null && decimal.isFinite ? decimal.toInt() : 0;
}

String? _normalizedProfileText(Object? value) {
  if (value is! String) return null;
  final normalized = value.trim();
  return normalized.isEmpty ? null : normalized;
}

class PostEngagementCounts {
  const PostEngagementCounts({
    required this.likeCount,
    required this.commentCount,
  });

  final int likeCount;
  final int commentCount;

  factory PostEngagementCounts.fromMap(Map<String, dynamic> map) {
    return PostEngagementCounts(
      likeCount: _normalizedCount(map['like_count']),
      commentCount: _normalizedCount(map['comment_count']),
    );
  }
}

class FeedPost {
  const FeedPost({
    required this.id,
    required this.authorId,
    required this.contentType,
    required this.title,
    required this.description,
    required this.likeCount,
    required this.commentCount,
    required this.createdAt,
    required this.authorName,
    required this.username,
    required this.avatarUrl,
    required this.mediaUrl,
    this.mediaUrls = const [],
    this.thumbnailUrl,
  });

  final String id;
  final String authorId;
  final String contentType;
  final String title;
  final String? description;
  final int likeCount;
  final int commentCount;
  final DateTime createdAt;
  final String authorName;
  final String username;
  final String? avatarUrl;
  final String? mediaUrl;
  final List<String> mediaUrls;
  final String? thumbnailUrl;

  factory FeedPost.fromMap(
    Map<String, dynamic> map, {
    String? resolvedMediaUrl,
    List<String> resolvedMediaUrls = const [],
    String? resolvedThumbnailUrl,
  }) {
    final author = map['author'] is Map<String, dynamic>
        ? map['author'] as Map<String, dynamic>
        : <String, dynamic>{};
    final displayName = _normalizedProfileText(author['display_name']) ?? '';
    final username = _normalizedProfileText(author['username']) ?? '';
    final avatarUrl = _normalizedProfileText(author['avatar_url']);

    return FeedPost(
      id: map['id'] as String,
      authorId: map['author_id'] as String,
      contentType: map['content_type'] as String? ?? 'text',
      title: map['title'] as String? ?? '',
      description: map['description'] as String?,
      likeCount: (map['like_count'] as num?)?.toInt() ?? 0,
      commentCount: (map['comment_count'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      authorName: displayName.isNotEmpty
          ? displayName
          : (username.isNotEmpty ? username : 'LikeDo'),
      username: username,
      avatarUrl: avatarUrl,
      mediaUrl: resolvedMediaUrl,
      thumbnailUrl: resolvedThumbnailUrl,
      mediaUrls: List.unmodifiable(
        resolvedMediaUrls.isEmpty && resolvedMediaUrl != null
            ? [resolvedMediaUrl]
            : resolvedMediaUrls,
      ),
    );
  }
}
