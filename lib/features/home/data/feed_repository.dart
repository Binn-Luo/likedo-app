import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../../../core/auth/auth_service.dart';
import '../../shorts/data/shorts_comment.dart';
import 'feed_post.dart';

enum FeedChannel {
  all,
  recommended,
  following,
  live,
  audio,
}


class FeedRepository {
  static const _pageSize = 10;
  static const nearbyPageSize = _pageSize;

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

  static List<String> mergeResolvedMediaUrls(
    List<String> resolvedUrls,
    String? fallbackUrl,
  ) {
    final urls = List<String>.of(resolvedUrls);
    if (urls.isEmpty && fallbackUrl != null && fallbackUrl.trim().isNotEmpty) {
      urls.add(fallbackUrl);
    }
    return List.unmodifiable(urls);
  }

  static String? fallbackMediaPathForPost({
    required String contentType,
    required String? thumbnailPath,
    required String? mediaPath,
  }) {
    final isVideo = contentType == 'video' || contentType == 'short_video';
    if (isVideo) return mediaPath;
    return thumbnailPath?.trim().isNotEmpty == true
        ? thumbnailPath
        : mediaPath;
  }

  /// Even public feed reads are tied to the viewer identity snapshot: a response
  /// started before logout or account switching must not resolve media into a
  /// later session's UI state.
  Future<List<FeedPost>> fetchPage({
    required int offset,
    required FeedChannel channel,
    String? category,
  }) async {
    if (!AppConfig.supabaseConfigured) return [];

    final client = Supabase.instance.client;
    final readSession = AuthService.instance.sessionSnapshot;
    final followingSession =
        channel == FeedChannel.following && readSession.userId != null
            ? readSession
            : null;
    // Commerce belongs in the dedicated Shop tab, never in the Home feed.
    var query = client
        .from('posts')
        .select(_postColumns)
        .neq('content_type', 'product');

    switch (channel) {
      case FeedChannel.all:
      case FeedChannel.recommended:
        query = query.eq('visibility', 'public');
        break;
      case FeedChannel.live:
        query = query
            .eq('visibility', 'public')
            .eq('content_type', 'live');
        break;
      case FeedChannel.audio:
        query = query
            .eq('visibility', 'public')
            .eq('content_type', 'audio');
        break;
      case FeedChannel.following:
        final user = client.auth.currentUser;
        if (user == null) {
          // Guests can still browse this destination, but only public content.
          query = query.eq('visibility', 'public');
          break;
        }
        if (followingSession == null || followingSession.userId != user.id) {
          throw StateError('The signed-in account changed. Please retry.');
        }

        final followRows = await client
            .from('follows')
            .select('following_id')
            .eq('follower_id', followingSession.userId!);
        _ensureCurrentReadSession(followingSession);
        final followedIds = followRows
            .map((row) => row['following_id'] as String)
            .toList(growable: false);
        if (followedIds.isEmpty) return [];

        // Do not force visibility=public here. RLS also allows followers-only
        // posts from creators this account follows; it remains the authority.
        query = query.inFilter('author_id', followedIds);
    }

    if (category != null) {
      query = query.eq('category', category);
    }

    // Recommended is currently a transparent, deterministic popularity feed.
    // It uses engagement counts already maintained on posts, then recency as a
    // tie-breaker. Personalized ranking can replace this once watch/quality
    // signals and recommendation infrastructure are available.
    final orderedQuery = channel == FeedChannel.recommended
        ? query
            .order('like_count', ascending: false)
            .order('comment_count', ascending: false)
            .order('created_at', ascending: false)
            .order('id', ascending: false)
        : query
            .order('created_at', ascending: false)
            .order('id', ascending: false);
    try {
      final rows = await orderedQuery.range(offset, offset + _pageSize - 1);
      _ensureCurrentIdentity(readSession);
      if (followingSession != null) {
        _ensureCurrentReadSession(followingSession);
      }
      final posts = await _resolvePostsMedia(client, rows, session: readSession);
      _ensureCurrentIdentity(readSession);
      if (followingSession != null) {
        _ensureCurrentReadSession(followingSession);
      }
      return posts;
    } on PostgrestException catch (error) {
      if (category != null &&
          (error.code == '42703' || error.code == 'PGRST204')) {
        throw StateError('CONTENT_CATEGORY_SCHEMA_NOT_DEPLOYED');
      }
      rethrow;
    }
  }

  /// Fetches only public posts for a creator profile, including guest viewers.
  Future<List<FeedPost>> fetchPublicPostsByAuthor(
    String authorId, {
    int limit = 60,
  }) async {
    if (!AppConfig.supabaseConfigured) return [];
    final client = Supabase.instance.client;
    final session = AuthService.instance.sessionSnapshot;
    final rows = await client
        .from('posts')
        .select(_postColumns)
        .eq('author_id', authorId)
        .eq('visibility', 'public')
        .neq('content_type', 'product')
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .limit(limit);
    _ensureCurrentIdentity(session);
    final posts = await _resolvePostsMedia(client, rows, session: session);
    _ensureCurrentIdentity(session);
    return posts;
  }

  /// The Dynamic destination is a single public stream for text-only,
  /// image-only, and mixed image-text posts. Other content families stay out.
  Future<List<FeedPost>> fetchDynamicPage({required int offset}) async {
    if (!AppConfig.supabaseConfigured) return [];
    final client = Supabase.instance.client;
    final session = AuthService.instance.sessionSnapshot;
    final rows = await client
        .from('posts')
        .select(_postColumns)
        .eq('visibility', 'public')
        .inFilter('content_type', ['text', 'image', 'image_text'])
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .range(offset, offset + _pageSize - 1);
    _ensureCurrentIdentity(session);
    return _resolvePostsMedia(client, rows, session: session);
  }

  Future<void> removeNearbyLocation(String postId, {required String expectedUserId}) async {
    final client = _requireClient();
    final session = AuthService.instance.sessionSnapshot;
    final user = _requireUser(client);
    _ensureExpectedReadUser(session, user, expectedUserId);
    await client.rpc('remove_nearby_post_location', params: {
      'p_post_id': postId,
    });
    _ensureCurrentReadSession(session);
  }

  Future<List<FeedPost>> fetchNearbyPage({
    required double latitude,
    required double longitude,
    required int offset,
  }) async {
    if (!AppConfig.supabaseConfigured) return [];
    final client = Supabase.instance.client;
    final session = AuthService.instance.sessionSnapshot;
    final result = await client.rpc('fetch_nearby_post_ids', params: {
      'p_latitude': latitude,
      'p_longitude': longitude,
      'p_radius_km': 25,
      'p_result_limit': _pageSize,
      'p_result_offset': offset,
    });
    _ensureCurrentIdentity(session);
    final ids = (result as List)
        .map((row) => row['post_id'] as String)
        .toList(growable: false);
    if (ids.isEmpty) return [];
    final rows = await client
        .from('posts')
        .select(_postColumns)
        .eq('visibility', 'public')
        .neq('content_type', 'product')
        .inFilter('id', ids);
    _ensureCurrentIdentity(session);
    final byId = <String, Map<String, dynamic>>{
      for (final row in rows) row['id'] as String: Map<String, dynamic>.from(row),
    };
    final orderedRows = ids.map((id) => byId[id]).whereType<Map<String, dynamic>>().toList(growable: false);
    return _resolvePostsMedia(client, orderedRows, session: session);
  }

  Future<FeedPost?> fetchPostById(String postId) async {
    if (!AppConfig.supabaseConfigured) return null;
    final client = Supabase.instance.client;
    final session = AuthService.instance.sessionSnapshot;
    final row = await client
        .from('posts')
        .select(_postColumns)
        .eq('id', postId)
        .maybeSingle();
    _ensureCurrentIdentity(session);
    if (row == null) return null;
    final posts = await _resolvePostsMedia(client, [Map<String, dynamic>.from(row)], session: session);
    _ensureCurrentIdentity(session);
    return posts.isEmpty ? null : posts.first;
  }

  /// Reads counters maintained by database triggers. UI must not treat a
  /// client-side increment as the authoritative count.
  Future<PostEngagementCounts?> fetchPostCounts(String postId) async {
    if (!AppConfig.supabaseConfigured) return null;
    final session = AuthService.instance.sessionSnapshot;
    try {
      final row = await Supabase.instance.client
          .from('posts')
          .select('like_count, comment_count')
          .eq('id', postId)
          .maybeSingle();
      _ensureCurrentIdentity(session);
      if (row == null) return null;
      return PostEngagementCounts.fromMap(Map<String, dynamic>.from(row));
    } catch (_) {
      _ensureCurrentIdentity(session);
      // A successful action should not fail because this refresh is unavailable.
      return null;
    }
  }

  Future<bool> hasFollowed(
    String authorId, {
    required String expectedUserId,
  }) async {
    final client = _requireClient();
    final session = AuthService.instance.sessionSnapshot;
    final user = _requireUser(client);
    _ensureExpectedReadUser(session, user, expectedUserId);
    if (user.id == authorId) return false;
    final row = await client
        .from('follows')
        .select('following_id')
        .eq('follower_id', expectedUserId)
        .eq('following_id', authorId)
        .maybeSingle();
    _ensureCurrentReadSession(session);
    return row != null;
  }


  void _ensureExpectedReadUser(
    AuthSessionSnapshot session,
    User user,
    String expectedUserId,
  ) {
    if (user.id != expectedUserId || session.userId != expectedUserId) {
      throw StateError('The signed-in account changed. Please retry.');
    }
    _ensureCurrentReadSession(session);
  }

  void _ensureCurrentIdentity(AuthSessionSnapshot session) {
    if (!AuthService.instance.isCurrentIdentity(session)) {
      throw StateError('The account identity changed. Please retry.');
    }
  }

  void _ensureCurrentReadSession(AuthSessionSnapshot session) {
    if (!AuthService.instance.isCurrentSession(session)) {
      throw StateError('The signed-in account changed. Please retry.');
    }
  }

  Future<bool> toggleFollow(String authorId, {required String expectedUserId}) async {
    final client = _requireClient();
    final session = AuthService.instance.sessionSnapshot;
    final user = _requireUser(client);
    _ensureExpectedReadUser(session, user, expectedUserId);
    if (user.id == authorId) {
      throw StateError('You cannot follow your own account.');
    }
    final existing = await client
        .from('follows')
        .select('following_id')
        .eq('follower_id', expectedUserId)
        .eq('following_id', authorId)
        .maybeSingle();
    _ensureCurrentReadSession(session);

    if (existing != null) {
      await client
          .from('follows')
          .delete()
          .eq('follower_id', expectedUserId)
          .eq('following_id', authorId);
      _ensureCurrentReadSession(session);
      return false;
    }

    await client.from('follows').insert({
      'follower_id': expectedUserId,
      'following_id': authorId,
    });
    _ensureCurrentReadSession(session);
    return true;
  }

  Future<List<FeedPost>> fetchShortsPage({required int offset}) async {
    if (!AppConfig.supabaseConfigured) return [];

    final client = Supabase.instance.client;
    final session = AuthService.instance.sessionSnapshot;
    final rows = await client
        .from('posts')
        .select(_postColumns)
        .eq('visibility', 'public')
        .eq('content_type', 'short_video')
        .not('media_url', 'is', null)
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .range(offset, offset + _pageSize - 1);
    _ensureCurrentIdentity(session);
    return _resolvePostsMedia(client, rows, session: session);
  }

  Future<List<FeedPost>> searchPublicPosts(
    String value, {
    int limit = 30,
  }) async {
    final term = value.trim();
    if (!AppConfig.supabaseConfigured || term.isEmpty) return [];
    if (term.length > 80) {
      throw ArgumentError('Search terms cannot exceed 80 characters.');
    }

    final client = Supabase.instance.client;
    final session = AuthService.instance.sessionSnapshot;
    final escaped = term
        .replaceAll('\\', '\\\\')
        .replaceAll('%', '\\%')
        .replaceAll('_', '\\_');
    final pattern = '%$escaped%';

    final resultSets = await Future.wait([
      client.from('posts').select(_postColumns)
          .eq('visibility', 'public')
          .ilike('title', pattern)
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .limit(limit),
      client.from('posts').select(_postColumns)
          .eq('visibility', 'public')
          .ilike('description', pattern)
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .limit(limit),
    ]);

    _ensureCurrentIdentity(session);
    final byId = <String, Map<String, dynamic>>{};
    for (final rows in resultSets) {
      for (final row in rows) {
        byId[row['id'] as String] = Map<String, dynamic>.from(row);
      }
    }
    final rows = byId.values.toList()
      ..sort((a, b) {
        final aDate = DateTime.tryParse(a['created_at'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final bDate = DateTime.tryParse(b['created_at'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final dateOrder = bDate.compareTo(aDate);
        if (dateOrder != 0) return dateOrder;
        return (b['id'] as String).compareTo(a['id'] as String);
      });
    final selected = rows.take(limit).toList(growable: false);
    return _resolvePostsMedia(client, selected, session: session);
  }

  Future<bool> hasLiked(
    String postId, {
    required String expectedUserId,
  }) async {
    final client = _requireClient();
    final session = AuthService.instance.sessionSnapshot;
    final user = _requireUser(client);
    _ensureExpectedReadUser(session, user, expectedUserId);
    final row = await client
        .from('post_likes')
        .select('post_id')
        .eq('post_id', postId)
        .eq('user_id', expectedUserId)
        .maybeSingle();
    _ensureCurrentReadSession(session);
    return row != null;
  }

  Future<bool> hasBookmarked(
    String postId, {
    required String expectedUserId,
  }) async {
    final client = _requireClient();
    final session = AuthService.instance.sessionSnapshot;
    final user = _requireUser(client);
    _ensureExpectedReadUser(session, user, expectedUserId);
    final row = await client
        .from('bookmarks')
        .select('post_id')
        .eq('post_id', postId)
        .eq('user_id', expectedUserId)
        .maybeSingle();
    _ensureCurrentReadSession(session);
    return row != null;
  }

  Future<bool> toggleLike(String postId, {required String expectedUserId}) async {
    final client = _requireClient();
    final session = AuthService.instance.sessionSnapshot;
    final user = _requireUser(client);
    _ensureExpectedReadUser(session, user, expectedUserId);
    final existing = await client
        .from('post_likes')
        .select('post_id')
        .eq('post_id', postId)
        .eq('user_id', expectedUserId)
        .maybeSingle();
    _ensureCurrentReadSession(session);

    if (existing != null) {
      await client
          .from('post_likes')
          .delete()
          .eq('post_id', postId)
          .eq('user_id', expectedUserId);
      _ensureCurrentReadSession(session);
      return false;
    }

    await client.from('post_likes').insert({
      'post_id': postId,
      'user_id': expectedUserId,
    });
    _ensureCurrentReadSession(session);
    return true;
  }

  Future<bool> toggleBookmark(String postId, {required String expectedUserId}) async {
    final client = _requireClient();
    final session = AuthService.instance.sessionSnapshot;
    final user = _requireUser(client);
    _ensureExpectedReadUser(session, user, expectedUserId);
    final existing = await client
        .from('bookmarks')
        .select('post_id')
        .eq('post_id', postId)
        .eq('user_id', expectedUserId)
        .maybeSingle();
    _ensureCurrentReadSession(session);

    if (existing != null) {
      await client
          .from('bookmarks')
          .delete()
          .eq('post_id', postId)
          .eq('user_id', expectedUserId);
      _ensureCurrentReadSession(session);
      return false;
    }

    await client.from('bookmarks').insert({
      'post_id': postId,
      'user_id': expectedUserId,
    });
    _ensureCurrentReadSession(session);
    return true;
  }

  Future<List<ShortsComment>> fetchShortsComments(String postId) async {
    if (!AppConfig.supabaseConfigured) return [];

    final session = AuthService.instance.sessionSnapshot;
    final rows = await Supabase.instance.client
        .from('comments')
        .select('''
          id,
          post_id,
          user_id,
          content,
          created_at,
          author:profiles!comments_user_id_fkey(
            username,
            display_name,
            avatar_url
          )
        ''')
        .eq('post_id', postId)
        .order('created_at', ascending: true);
    _ensureCurrentIdentity(session);

    return rows.map(ShortsComment.fromMap).toList(growable: false);
  }

  Future<void> addShortsComment(
    String postId,
    String content, {
    required String expectedUserId,
  }) async {
    final client = _requireClient();
    final session = AuthService.instance.sessionSnapshot;
    final user = _requireUser(client);
    _ensureExpectedReadUser(session, user, expectedUserId);
    final trimmed = content.trim();
    if (trimmed.isEmpty || trimmed.length > 3000) {
      throw ArgumentError('Comment must contain 1 to 3000 characters.');
    }

    await client.from('comments').insert({
      'post_id': postId,
      'user_id': user.id,
      'content': trimmed,
    });
    _ensureCurrentReadSession(session);
  }

  SupabaseClient _requireClient() {
    if (!AppConfig.supabaseConfigured) {
      throw StateError('Supabase has not been configured.');
    }
    return Supabase.instance.client;
  }

  User _requireUser(SupabaseClient client) {
    final user = client.auth.currentUser;
    if (user == null) {
      throw StateError('Sign in is required for this action.');
    }
    return user;
  }

  Future<List<FeedPost>> _resolvePostsMedia(
    SupabaseClient client,
    List<Map<String, dynamic>> rows, {
    required AuthSessionSnapshot session,
  }) async {
    if (rows.isEmpty) return [];

    final postIds = rows.map((row) => row['id'] as String).toList();
    final mediaRows = await client
        .from('post_media')
        .select('post_id, object_path, media_type, sort_order, is_primary')
        .inFilter('post_id', postIds)
        .order('sort_order', ascending: true)
        .order('id', ascending: true);
    _ensureCurrentIdentity(session);

    final mediaByPost = <String, List<Map<String, dynamic>>>{};
    for (final media in mediaRows) {
      final postId = media['post_id'] as String;
      mediaByPost.putIfAbsent(postId, () => []).add(media);
    }

    // Resolve a creator collection's selected cover from its member post.
    final collectionIds = rows
        .where((row) => row['content_type'] == 'collection')
        .map((row) => row['id'] as String)
        .toList(growable: false);
    final collectionCoverUrls = <String, String>{};
    if (collectionIds.isNotEmpty) {
      final coverRows = await client
          .from('post_collections')
          .select('post_id, cover_post_id')
          .inFilter('post_id', collectionIds);
      _ensureCurrentIdentity(session);
      final coverIds = coverRows
          .map((row) => row['cover_post_id'] as String?)
          .whereType<String>()
          .toSet()
          .toList(growable: false);
      if (coverIds.isNotEmpty) {
        final coverPosts = await client
            .from('posts')
            .select(_postColumns)
            .inFilter('id', coverIds);
        _ensureCurrentIdentity(session);
        final coverPostMaps = coverPosts
            .map((row) => Map<String, dynamic>.from(row))
            .toList(growable: false);
        final imageCoverRows = coverPostMaps
            .where((row) => row['content_type'] != 'video' && row['content_type'] != 'short_video')
            .toList(growable: false);
        final resolvedImageCovers = imageCoverRows.isEmpty
            ? <FeedPost>[]
            : await _resolvePostsMedia(client, imageCoverRows, session: session);
        final urlByCoverId = <String, String?>{
          for (final post in resolvedImageCovers) post.id: post.mediaUrl,
        };
        for (final row in coverPostMaps.where((row) =>
            row['content_type'] == 'video' || row['content_type'] == 'short_video')) {
          final coverId = row['id'] as String;
          final thumbUrl = await _resolveMediaUrl(
            client,
            row['thumbnail_url'] as String?,
            session: session,
          );
          urlByCoverId[coverId] = thumbUrl;
        }
        for (final cover in coverRows) {
          final postId = cover['post_id'] as String;
          final coverId = cover['cover_post_id'] as String?;
          final url = coverId == null ? null : urlByCoverId[coverId];
          if (url != null) collectionCoverUrls[postId] = url;
        }
      }
    }

    return Future.wait(rows.map((row) async {
      final postId = row['id'] as String;
      final collectionCoverUrl = collectionCoverUrls[postId];
      if (collectionCoverUrl != null) {
        return FeedPost.fromMap(
          row,
          resolvedMediaUrl: collectionCoverUrl,
          resolvedMediaUrls: [collectionCoverUrl],
          resolvedThumbnailUrl: collectionCoverUrl,
        );
      }
      final attached = mediaByPost[postId] ?? const <Map<String, dynamic>>[];
      final validMedia = attached.where((media) {
        final path = media['object_path'] as String?;
        return path != null && path.trim().isNotEmpty;
      }).toList(growable: false);
      final paths = validMedia
          .map((media) => media['object_path'] as String)
          .toList(growable: false);

      final fallbackPath = fallbackMediaPathForPost(
        contentType: row['content_type'] as String? ?? 'text',
        thumbnailPath: row['thumbnail_url'] as String?,
        mediaPath: row['media_url'] as String?,
      );

      final resolvedByPath = <String, String>{};
      for (final path in paths) {
        final url = await _resolveMediaUrl(client, path, session: session);
        _ensureCurrentIdentity(session);
        if (url != null) resolvedByPath[path] = url;
      }
      final resolvedMediaUrls = paths
          .map((path) => resolvedByPath[path])
          .whereType<String>()
          .toList(growable: false);

      final fallback = resolvedMediaUrls.isEmpty
          ? await _resolveMediaUrl(client, fallbackPath, session: session)
          : null;
      _ensureCurrentIdentity(session);
      final mediaUrls = mergeResolvedMediaUrls(
        resolvedMediaUrls,
        fallback,
      );

      final primary = validMedia.where((media) => media['is_primary'] == true);
      final primaryPath =
          primary.isEmpty ? null : primary.first['object_path'] as String?;
      final primaryUrl =
          primaryPath == null ? null : resolvedByPath[primaryPath];

      final thumbnailUrl = await _resolveMediaUrl(
        client,
        row['thumbnail_url'] as String?,
        session: session,
      );
      _ensureCurrentIdentity(session);
      return FeedPost.fromMap(
        row,
        resolvedMediaUrl: primaryUrl ?? (mediaUrls.isEmpty ? null : mediaUrls.first),
        resolvedMediaUrls: mediaUrls,
        resolvedThumbnailUrl: thumbnailUrl,
      );
    }));
  }

  Future<String?> _resolveMediaUrl(
    SupabaseClient client,
    String? path, {
    required AuthSessionSnapshot session,
  }) async {
    _ensureCurrentIdentity(session);
    if (path == null || path.trim().isEmpty) return null;

    final uri = Uri.tryParse(path);
    if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
      return path;
    }

    try {
      // The bucket is private. Supabase Storage RLS permits signed reads only
      // when the associated post is public, including for anonymous guests.
      final url = await client.storage
          .from('post-media')
          .createSignedUrl(path, 60 * 60);
      _ensureCurrentIdentity(session);
      return url;
    } catch (_) {
      _ensureCurrentIdentity(session);
      // Keep the post visible even if its media is unavailable or restricted.
      return null;
    }
  }
}
