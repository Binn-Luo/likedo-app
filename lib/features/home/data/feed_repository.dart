import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import 'feed_post.dart';

enum FeedChannel {
  all,
  recommended,
  following,
  live,
}

class FeedRepository {
  static const _pageSize = 10;

  static const _postColumns = '''
    id,
    author_id,
    content_type,
    title,
    description,
    media_url,
    thumbnail_url,
    like_count,
    comment_count,
    created_at,
    author:profiles!posts_author_id_fkey(
      username,
      display_name,
      avatar_url
    )
  ''';

  Future<List<FeedPost>> fetchPage({
    required int offset,
    required FeedChannel channel,
  }) async {
    if (!AppConfig.supabaseConfigured) return [];

    final client = Supabase.instance.client;
    var query = client
        .from('posts')
        .select(_postColumns)
        .eq('visibility', 'public');

    switch (channel) {
      case FeedChannel.all:
      case FeedChannel.recommended:
        break;
      case FeedChannel.live:
        query = query.eq('content_type', 'live');
        break;
      case FeedChannel.following:
        final user = client.auth.currentUser;
        if (user == null) return [];

        final followRows = await client
            .from('follows')
            .select('following_id')
            .eq('follower_id', user.id);
        final followedIds = followRows
            .map((row) => row['following_id'] as String)
            .toList(growable: false);
        if (followedIds.isEmpty) return [];
        query = query.inFilter('author_id', followedIds);
    }

    final rows = await query
        .order('created_at', ascending: false)
        .range(offset, offset + _pageSize - 1);

    return Future.wait(rows.map((row) async {
      final path = (row['thumbnail_url'] as String?)?.trim().isNotEmpty == true
          ? row['thumbnail_url'] as String
          : row['media_url'] as String?;

      final mediaUrl = await _resolveMediaUrl(client, path);
      return FeedPost.fromMap(row, resolvedMediaUrl: mediaUrl);
    }));
  }

  Future<List<FeedPost>> fetchShortsPage({required int offset}) async {
    if (!AppConfig.supabaseConfigured) return [];

    final client = Supabase.instance.client;
    final rows = await client
        .from('posts')
        .select(_postColumns)
        .eq('visibility', 'public')
        .eq('content_type', 'short_video')
        .not('media_url', 'is', null)
        .order('created_at', ascending: false)
        .range(offset, offset + _pageSize - 1);

    return Future.wait(rows.map((row) async {
      final mediaUrl = await _resolveMediaUrl(
        client,
        row['media_url'] as String?,
      );
      return FeedPost.fromMap(row, resolvedMediaUrl: mediaUrl);
    }));
  }

  Future<String?> _resolveMediaUrl(
    SupabaseClient client,
    String? path,
  ) async {
    if (path == null || path.trim().isEmpty) return null;

    final uri = Uri.tryParse(path);
    if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
      return path;
    }

    try {
      // The bucket is private. Supabase Storage RLS permits signed reads only
      // when the associated post is public, including for anonymous guests.
      return await client.storage
          .from('post-media')
          .createSignedUrl(path, 60 * 60);
    } catch (_) {
      // Keep the post visible even if its media is unavailable or restricted.
      return null;
    }
  }
}
