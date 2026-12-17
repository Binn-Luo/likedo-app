class PostEngagementCounts {
  const PostEngagementCounts({
    required this.likeCount,
    required this.commentCount,
  });

  final int likeCount;
  final int commentCount;

  factory PostEngagementCounts.fromMap(Map<String, dynamic> map) {
    return PostEngagementCounts(
      likeCount: (map['like_count'] as num?)?.toInt() ?? 0,
      commentCount: (map['comment_count'] as num?)?.toInt() ?? 0,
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
      authorName: (author['display_name'] as String?)?.trim().isNotEmpty == true
          ? author['display_name'] as String
          : (author['username'] as String? ?? 'LikeDo'),
      username: author['username'] as String? ?? '',
      avatarUrl: author['avatar_url'] as String?,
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
