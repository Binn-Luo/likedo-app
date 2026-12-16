import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/auth/auth_service.dart';

class CollectionPost {
  const CollectionPost({
    required this.id,
    required this.title,
    required this.contentType,
    required this.visibility,
    this.description,
  });

  final String id;
  final String title;
  final String contentType;
  final String visibility;
  final String? description;

  factory CollectionPost.fromMap(Map<String, dynamic> row) => CollectionPost(
        id: row['id'] as String,
        title: row['title'] as String? ?? '',
        contentType: row['content_type'] as String? ?? 'text',
        visibility: row['visibility'] as String? ?? 'public',
        description: row['description'] as String?,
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
  });

  final String id;
  final String title;
  final String collectionType;
  final String visibility;
  final String? description;
  final List<CollectionPost> items;
}

class PostCollectionRepository {
  SupabaseClient get _client => Supabase.instance.client;

  String get _userId {
    final id = AuthService.instance.currentUser?.id;
    if (id == null) throw StateError('Sign in is required.');
    return id;
  }

  Future<List<CollectionPost>> fetchEligiblePosts(String type) async {
    final rows = await _client
        .from('posts')
        .select('id, title, content_type, visibility, description')
        .eq('author_id', _userId)
        .neq('content_type', 'collection')
        .order('created_at', ascending: false)
        .limit(200);
    final eligible = rows.where((row) {
      final contentType = row['content_type'] as String? ?? '';
      if (type == 'videos') {
        return contentType == 'video' || contentType == 'short_video';
      }
      return const {'video', 'short_video', 'image_text', 'text', 'live', 'product'}
          .contains(contentType);
    });
    return eligible.map((row) => CollectionPost.fromMap(row)).toList(growable: false);
  }

  Future<String> save({
    String? collectionId,
    required String title,
    required String description,
    required String visibility,
    required String collectionType,
    required List<String> itemIds,
  }) async {
    final result = await _client.rpc('save_post_collection', params: {
      'p_collection_id': collectionId,
      'p_title': title,
      'p_description': description,
      'p_visibility': visibility,
      'p_collection_type': collectionType,
      'p_item_ids': itemIds,
    });
    return result as String;
  }

  Future<PostCollection> fetch(String id) async {
    final parent = await _client
        .from('posts')
        .select('id, title, description, visibility')
        .eq('id', id)
        .eq('content_type', 'collection')
        .single();
    final meta = await _client
        .from('post_collections')
        .select('collection_type')
        .eq('post_id', id)
        .single();
    final links = await _client
        .from('post_collection_items')
        .select('item_post_id, sort_order')
        .eq('collection_id', id)
        .order('sort_order');
    final ids = links.map((row) => row['item_post_id'] as String).toList();
    final items = ids.isEmpty
        ? <CollectionPost>[]
        : (await _client
                .from('posts')
                .select('id, title, content_type, visibility, description')
                .inFilter('id', ids))
            .map((row) => CollectionPost.fromMap(row))
            .toList();
    final byId = {for (final item in items) item.id: item};
    return PostCollection(
      id: id,
      title: parent['title'] as String? ?? '',
      description: parent['description'] as String?,
      visibility: parent['visibility'] as String? ?? 'public',
      collectionType: meta['collection_type'] as String,
      items: [
        for (final itemId in ids)
          if (byId[itemId] != null) byId[itemId]!,
      ],
    );
  }
}
