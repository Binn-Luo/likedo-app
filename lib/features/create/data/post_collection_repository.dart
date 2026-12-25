import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/auth/auth_service.dart';

class CollectionPost {
  const CollectionPost({
    required this.id,
    required this.title,
    required this.contentType,
    required this.visibility,
    this.description,
    this.mediaUrl,
    this.thumbnailUrl,
  });

  final String id;
  final String title;
  final String contentType;
  final String visibility;
  final String? description;
  final String? mediaUrl;
  final String? thumbnailUrl;

  factory CollectionPost.fromMap(Map<String, dynamic> row) => CollectionPost(
        id: row['id'] as String,
        title: row['title'] as String? ?? '',
        contentType: row['content_type'] as String? ?? 'text',
        visibility: row['visibility'] as String? ?? 'public',
        description: row['description'] as String?,
        mediaUrl: row['resolved_media_url'] as String?,
        thumbnailUrl: row['resolved_thumbnail_url'] as String?,
      );
}

class PostCollection {
  const PostCollection({
    required this.id,
    required this.title,
    required this.collectionType,
    required this.visibility,
    required this.items,
    this.description,
    this.coverPostId,
    this.coverUrl,
    required this.ownerId,
  });

  final String id;
  final String title;
  final String collectionType;
  final String visibility;
  final String? description;
  final String? coverPostId;
  final String? coverUrl;
  final String ownerId;
  final List<CollectionPost> items;
}

class PostCollectionRepository {
  SupabaseClient get _client => Supabase.instance.client;

  void _ensureIdentity(AuthSessionSnapshot snapshot) {
    if (!AuthService.instance.isCurrentIdentity(snapshot)) {
      throw StateError('The active account changed while loading this collection.');
    }
  }

  String _requireUserId(AuthSessionSnapshot snapshot) {
    final id = snapshot.userId;
    if (id == null) throw StateError('Sign in is required.');
    return id;
  }

  Future<List<CollectionPost>> fetchEligiblePosts(String type) async {
    final session = AuthService.instance.sessionSnapshot;
    final userId = _requireUserId(session);
    final rows = await _client
        .from('posts')
        .select('id, title, content_type, visibility, description')
        .eq('author_id', userId)
        .neq('content_type', 'collection')
        .order('created_at', ascending: false)
        .limit(200);
    _ensureIdentity(session);
    final eligible = rows.where((row) {
      final contentType = row['content_type'] as String? ?? '';
      if (type == 'videos') {
        return contentType == 'video' || contentType == 'short_video';
      }
      return const {'video', 'short_video', 'image_text', 'text', 'live', 'product'}
          .contains(contentType);
    });
    return eligible.map((row) => CollectionPost.fromMap(row)).toList(growable: true);
  }

  Future<String> save({
    String? collectionId,
    required String title,
    required String description,
    required String visibility,
    required String collectionType,
    required List<String> itemIds,
    String? coverPostId,
  }) async {
    final session = AuthService.instance.sessionSnapshot;
    _requireUserId(session);
    final result = await _client.rpc('save_post_collection', params: {
      'p_collection_id': collectionId,
      'p_title': title,
      'p_description': description,
      'p_visibility': visibility,
      'p_collection_type': collectionType,
      'p_item_ids': itemIds,
      'p_cover_post_id': coverPostId ?? itemIds.first,
    });
    _ensureIdentity(session);
    return result as String;
  }

  Future<PostCollection> fetch(String id) async {
    final session = AuthService.instance.sessionSnapshot;
    final parent = await _client
        .from('posts')
        .select('id, author_id, title, description, visibility')
        .eq('id', id)
        .eq('content_type', 'collection')
        .single();
    _ensureIdentity(session);
    final meta = await _client
        .from('post_collections')
        .select('collection_type, cover_post_id')
        .eq('post_id', id)
        .single();
    _ensureIdentity(session);
    final links = await _client
        .from('post_collection_items')
        .select('item_post_id, sort_order')
        .eq('collection_id', id)
        .order('sort_order');
    _ensureIdentity(session);
    final ids = links.map((row) => row['item_post_id'] as String).toList();
    _ensureIdentity(session);
    final rawItems = ids.isEmpty
        ? <Map<String, dynamic>>[]
        : (await _client
                .from('posts')
                .select('id, title, content_type, visibility, description, media_url, thumbnail_url')
                .inFilter('id', ids))
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
    _ensureIdentity(session);
    _ensureIdentity(session);
    final mediaRows = ids.isEmpty
        ? <Map<String, dynamic>>[]
        : (await _client
                .from('post_media')
                .select('post_id, object_path, media_type, sort_order, is_primary')
                .inFilter('post_id', ids)
                .order('sort_order'))
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
    _ensureIdentity(session);
    final mediaByPost = <String, List<Map<String, dynamic>>>{};
    for (final media in mediaRows) {
      mediaByPost.putIfAbsent(media['post_id'] as String, () => []).add(media);
    }
    Future<String?> resolve(String? path) async {
      if (path == null || path.trim().isEmpty) return null;
      final uri = Uri.tryParse(path);
      if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) return path;
      try {
        return await _client.storage.from('post-media').createSignedUrl(path, 3600);
      } catch (_) {
        return null;
      }
    }
    final items = <CollectionPost>[];
    for (final row in rawItems) {
      final id = row['id'] as String;
      final media = mediaByPost[id] ?? const <Map<String, dynamic>>[];
      final primary = media.where((item) => item['is_primary'] == true);
      final primaryMedia = primary.isNotEmpty ? primary.first : (media.isNotEmpty ? media.first : null);
      final mediaPath = primaryMedia?['object_path'] as String? ?? row['media_url'] as String?;
      final isVideo = row['content_type'] == 'video' || row['content_type'] == 'short_video';
      final thumbnailPath = row['thumbnail_url'] as String? ??
          (isVideo ? null : primaryMedia?['object_path'] as String? ?? row['media_url'] as String?);
      final url = await resolve(mediaPath);
      _ensureIdentity(session);
      final thumbnailUrl = await resolve(thumbnailPath);
      _ensureIdentity(session);
      items.add(CollectionPost.fromMap({
        ...row,
        'resolved_media_url': url,
        'resolved_thumbnail_url': thumbnailUrl,
      }));
    }
    _ensureIdentity(session);
    final byId = {for (final item in items) item.id: item};
    final coverId = meta['cover_post_id'] as String?;
    final coverUrl = coverId == null ? null : byId[coverId]?.thumbnailUrl;
    return PostCollection(
      id: id,
      title: parent['title'] as String? ?? '',
      description: parent['description'] as String?,
      visibility: parent['visibility'] as String? ?? 'public',
      collectionType: meta['collection_type'] as String,
      coverPostId: coverId,
      coverUrl: coverUrl,
      ownerId: parent['author_id'] as String,
      items: [
        for (final itemId in ids)
          if (byId[itemId] != null) byId[itemId]!,
      ],
    );
  }
}
