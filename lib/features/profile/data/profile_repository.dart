import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../../../core/auth/auth_service.dart';

class ProfileRepository {
  /// Whether an interrupted upload's Storage object can be removed.
  /// Never remove the object currently referenced by the profile.
  static bool shouldRemoveStagedAvatar({
    required String? activeAvatarUrl,
    required String candidateUrl,
  }) => activeAvatarUrl != candidateUrl;

  /// Removes relationship flags that belong to the previous viewer session.
  /// Public counters remain safe to display while the next session reloads.
  static Map<String, dynamic> clearViewerRelationship(
    Map<String, dynamic> stats,
  ) {
    final result = Map<String, dynamic>.from(stats)
      ..remove('viewerFollowsTarget')
      ..remove('targetFollowsViewer');
    return result;
  }

  SupabaseClient get _client {
    if (!AppConfig.supabaseConfigured) throw StateError('Supabase has not been configured.');
    return Supabase.instance.client;
  }

  User get _user {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in is required.');
    return user;
  }

  /// Public profile reads are available to guests; only public fields are selected.
  Future<Map<String, dynamic>?> fetchPublicProfile(String targetUserId) async {
    final session = AuthService.instance.sessionSnapshot;
    final row = await _client
        .from('profiles')
        .select('id, username, display_name, avatar_url, bio, created_at')
        .eq('id', targetUserId)
        .maybeSingle();
    _ensureCurrentIdentity(session);
    return row;
  }

  Future<Map<String, dynamic>> fetchPublicStats(String targetUserId) async {
    final session = AuthService.instance.sessionSnapshot;
    final result = await _client.rpc(
      'get_profile_social_stats',
      params: {'target_user_id': targetUserId},
    );
    _ensureCurrentIdentity(session);
    final row = result is List && result.isNotEmpty
        ? Map<String, dynamic>.from(result.first as Map)
        : <String, dynamic>{};
    return {
      'followers': (row['followers_count'] as num?)?.toInt() ?? 0,
      'following': (row['following_count'] as num?)?.toInt() ?? 0,
      'posts': (row['public_posts_count'] as num?)?.toInt() ?? 0,
      'likes': (row['public_likes_count'] as num?)?.toInt() ?? 0,
      'viewerFollowsTarget': row['viewer_follows_target'] == true,
      'targetFollowsViewer': row['target_follows_viewer'] == true,
    };
  }

  Future<Map<String, dynamic>?> fetchProfile({
    required String expectedUserId,
  }) async {
    final session = AuthService.instance.sessionSnapshot;
    final user = _user;
    _ensureExpectedUser(session, user, expectedUserId);
    final row = await _client.from('profiles')
        .select('id, username, display_name, avatar_url, bio, created_at')
        .eq('id', expectedUserId).maybeSingle();
    _ensureCurrentSession(session);
    return row;
  }

  Future<Map<String, dynamic>> fetchStats({
    required String expectedUserId,
  }) async {
    final session = AuthService.instance.sessionSnapshot;
    final user = _user;
    _ensureExpectedUser(session, user, expectedUserId);
    final result = await _client.rpc('get_profile_social_stats', params: {'target_user_id': expectedUserId});
    _ensureCurrentSession(session);
    final row = result is List && result.isNotEmpty
        ? Map<String, dynamic>.from(result.first as Map)
        : <String, dynamic>{};
    int mutualCount;
    try {
      final count = await _client.rpc(
        'get_profile_mutual_following_count',
        params: {'target_user_id': expectedUserId},
      );
      _ensureCurrentSession(session);
      mutualCount = (count as num).toInt();
    } on PostgrestException catch (error) {
      // Keep older production schemas compatible until this forward migration
      // is explicitly reconciled and deployed. The RPC avoids downloading every
      // follower/following ID once the migration is available.
      final functionMissing = error.code == '42883' ||
          error.code == 'PGRST202' ||
          error.message.toLowerCase().contains('get_profile_mutual_following_count');
      if (!functionMissing) rethrow;
      final followers = await _client.from('follows')
          .select('follower_id').eq('following_id', expectedUserId);
      _ensureCurrentSession(session);
      final following = await _client.from('follows')
          .select('following_id').eq('follower_id', expectedUserId);
      _ensureCurrentSession(session);
      final followerIds = followers.map((item) => item['follower_id'] as String).toSet();
      final followingIds = following.map((item) => item['following_id'] as String).toSet();
      mutualCount = followerIds.intersection(followingIds).length;
    }
    _ensureCurrentSession(session);
    return {
      'followers': row['followers_count'] ?? 0,
      'following': row['following_count'] ?? 0,
      'mutual': mutualCount,
      'likes': row['public_likes_count'] ?? 0,
    };
  }


  void _ensureExpectedUser(
    AuthSessionSnapshot session,
    User user,
    String expectedUserId,
  ) {
    if (user.id != expectedUserId || session.userId != expectedUserId) {
      throw StateError('The signed-in account changed. Please retry.');
    }
    _ensureCurrentSession(session);
  }

  void _ensureCurrentIdentity(AuthSessionSnapshot session) {
    if (!AuthService.instance.isCurrentIdentity(session)) {
      throw StateError('The account identity changed. Please retry.');
    }
  }

  void _ensureCurrentSession(AuthSessionSnapshot session) {
    if (!AuthService.instance.isCurrentSession(session)) {
      throw StateError('The signed-in account changed. Please retry.');
    }
  }

  Future<void> updateProfile({
    required String expectedUserId,
    required String displayName,
    required String bio,
  }) async {
    final session = AuthService.instance.sessionSnapshot;
    final user = _user;
    if (user.id != expectedUserId || session.userId != expectedUserId) {
      throw StateError('The signed-in account changed. Please reopen profile editing.');
    }
    final name = displayName.trim();
    final description = bio.trim();
    if (name.length > 40 || description.length > 300) {
      throw ArgumentError('Profile text is too long.');
    }
    final updated = await _client
        .from('profiles')
        .update({
          'display_name': name.isEmpty ? null : name,
          'bio': description,
        })
        .eq('id', expectedUserId)
        .select('id')
        .maybeSingle();
    if (updated == null) {
      throw StateError('Profile update was not applied for the expected account.');
    }
    if (!AuthService.instance.isCurrentSession(session)) {
      throw StateError('The signed-in account changed while saving the profile.');
    }
  }

  /// Removes interrupted uploads only while the owning account is active.
  /// The current avatar is never deleted, including after a lost RPC response.
  Future<void> recoverPendingAvatarUploads({
    required String expectedUserId,
  }) async {
    final session = AuthService.instance.sessionSnapshot;
    final user = _user;
    _ensureExpectedUser(session, user, expectedUserId);

    // Another device may still be uploading for the same account. Give
    // fresh receipts a grace period before considering them abandoned.
    final staleBefore = DateTime.now().toUtc().subtract(
      const Duration(hours: 1),
    );
    final rows = await _client
        .from('profile_avatar_uploads')
        .select('id, object_path')
        .eq('owner_id', expectedUserId)
        .lt('created_at', staleBefore.toIso8601String());
    _ensureCurrentSession(session);

    final profile = await _client
        .from('profiles')
        .select('avatar_url')
        .eq('id', expectedUserId)
        .maybeSingle();
    _ensureCurrentSession(session);
    final activeAvatarUrl = profile?['avatar_url'] as String?;
    final storage = _client.storage.from('avatars');

    for (final row in rows) {
      _ensureCurrentSession(session);
      final id = row['id'] as String;
      final objectPath = row['object_path'] as String;
      final publicUrl = storage.getPublicUrl(objectPath);

      // A timed-out attach RPC may already have committed. Preserve the
      // referenced object and only clear its stale tracking receipt.
      if (shouldRemoveStagedAvatar(
        activeAvatarUrl: activeAvatarUrl,
        candidateUrl: publicUrl,
      )) {
        await storage.remove([objectPath]);
        _ensureCurrentSession(session);
      }
      await _client
          .from('profile_avatar_uploads')
          .delete()
          .eq('id', id)
          .eq('owner_id', expectedUserId);
      _ensureCurrentSession(session);
    }
  }

  Future<String> uploadAvatar({
    required String expectedUserId,
    required Uint8List bytes,
    required String extension,
    required String contentType,
  }) async {
    final session = AuthService.instance.sessionSnapshot;
    final user = _user;
    if (user.id != expectedUserId || session.userId != expectedUserId) {
      throw StateError('The signed-in account changed. Please retry.');
    }
    if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
      throw ArgumentError('Avatar image must be between 1 byte and 5 MB.');
    }
    const allowedTypes = <String, String>{
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'webp': 'image/webp',
      'heic': 'image/heic',
    };
    final normalizedExtension = extension.toLowerCase();
    if (allowedTypes[normalizedExtension] != contentType) {
      throw ArgumentError('Unsupported avatar image format.');
    }

    final suffix = Random.secure().nextInt(1 << 32).toRadixString(16);
    final objectPath =
        '${expectedUserId}/${DateTime.now().microsecondsSinceEpoch}_${suffix}.${normalizedExtension}';
    final receipt = await _client
        .from('profile_avatar_uploads')
        .insert({
          'owner_id': expectedUserId,
          'object_path': objectPath,
          'upload_state': 'pending',
        })
        .select('id')
        .single();
    _ensureCurrentSession(session);
    final uploadId = receipt['id'] as String;
    final storage = _client.storage.from('avatars');

    try {
      await storage.uploadBinary(
        objectPath,
        bytes,
        fileOptions: FileOptions(
          contentType: contentType,
          cacheControl: '3600',
          upsert: false,
        ),
      );
      _ensureCurrentSession(session);

      await _client.rpc(
        'mark_profile_avatar_upload_uploaded',
        params: {'p_upload_id': uploadId},
      );
      _ensureCurrentSession(session);

      final publicUrl = storage.getPublicUrl(objectPath);
      await _client.rpc(
        'attach_profile_avatar_upload',
        params: {
          'p_upload_id': uploadId,
          'p_public_url': publicUrl,
        },
      );
      _ensureCurrentSession(session);
      return publicUrl;
    } catch (_) {
      // If the original account is still active, recover with its own credentials.
      // If it changed, leave the owner-scoped receipt for that account's next visit.
      if (AuthService.instance.isCurrentSession(session)) {
        try {
          await recoverPendingAvatarUploads(expectedUserId: expectedUserId);
        } catch (_) {
          // Keep the original error; the durable receipt remains recoverable.
        }
      }
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchPosts(
    ProfilePostCategory category, {
    required String expectedUserId,
  }) async {
    final session = AuthService.instance.sessionSnapshot;
    final user = _user;
    if (user.id != expectedUserId || session.userId != expectedUserId) {
      throw StateError('The signed-in account changed. Please retry.');
    }
    List<Map<String, dynamic>> rows;
    switch (category) {
      case ProfilePostCategory.works:
        final result = await _client.from('posts')
            .select('id, title, content_type, created_at, visibility, media_url, thumbnail_url')
            .eq('author_id', user.id)
            .neq('visibility', 'private')
            .order('created_at', ascending: false).limit(60);
        rows = result.map((row) => Map<String, dynamic>.from(row)).toList();
        break;
      case ProfilePostCategory.private:
        final result = await _client.from('posts')
            .select('id, title, content_type, created_at, visibility, media_url, thumbnail_url')
            .eq('author_id', user.id).eq('visibility', 'private')
            .order('created_at', ascending: false).limit(60);
        rows = result.map((row) => Map<String, dynamic>.from(row)).toList();
        break;
      case ProfilePostCategory.liked:
        final result = await _client.from('post_likes').select('''
          post:posts!post_likes_post_id_fkey(
            id, title, content_type, created_at, visibility, media_url, thumbnail_url
          )
        ''').eq('user_id', user.id).order('created_at', ascending: false).limit(60);
        rows = result.map((row) => row['post'])
            .whereType<Map<String, dynamic>>()
            .map((row) => Map<String, dynamic>.from(row)).toList();
        break;
      case ProfilePostCategory.saved:
        final result = await _client.from('bookmarks').select('''
          post:posts!bookmarks_post_id_fkey(
            id, title, content_type, created_at, visibility, media_url, thumbnail_url
          )
        ''').eq('user_id', user.id).order('created_at', ascending: false).limit(60);
        rows = result.map((row) => row['post'])
            .whereType<Map<String, dynamic>>()
            .map((row) => Map<String, dynamic>.from(row)).toList();
        break;
    }
    if (!AuthService.instance.isCurrentSession(session)) {
      throw StateError('The signed-in account changed while loading profile posts.');
    }
    return _resolvePostThumbnails(rows, session);
  }

  Future<List<Map<String, dynamic>>> _resolvePostThumbnails(
    List<Map<String, dynamic>> rows,
    AuthSessionSnapshot session,
  ) async {
    if (!AuthService.instance.isCurrentSession(session)) {
      throw StateError('The signed-in account changed while loading profile posts.');
    }
    if (rows.isEmpty) return rows;
    final mediaByPost = <String, List<Map<String, dynamic>>>{};

    Future<void> loadMediaFor(List<String> postIds) async {
      if (postIds.isEmpty) return;
      final mediaRows = await _client.from('post_media')
          .select('post_id, object_path, media_type, sort_order, is_primary')
          .inFilter('post_id', postIds)
          .order('sort_order', ascending: true)
          .order('id', ascending: true);
      if (!AuthService.instance.isCurrentSession(session)) {
        throw StateError('The signed-in account changed while loading profile media.');
      }
      for (final media in mediaRows) {
        final id = media['post_id'] as String;
        mediaByPost.putIfAbsent(id, () => []).add(Map<String, dynamic>.from(media));
      }
    }

    final postIds = rows.map((row) => row['id'] as String).toList();
    await loadMediaFor(postIds);
    if (!AuthService.instance.isCurrentSession(session)) {
      throw StateError('The signed-in account changed while loading profile media.');
    }

    final videoTypes = {'video', 'short_video'};
    final collectionRows = rows.where((row) => row['content_type'] == 'collection').toList();
    final collectionCoverById = <String, String>{};
    final collectionCoverFallbackById = <String, String?>{};
    if (collectionRows.isNotEmpty) {
      final collectionLinks = await _client.from('post_collections')
          .select('post_id, cover_post_id')
          .inFilter('post_id', collectionRows.map((row) => row['id'] as String).toList());
      final coverIds = <String>[];
      if (!AuthService.instance.isCurrentSession(session)) {
        throw StateError('The signed-in account changed while loading collections.');
      }
      for (final link in collectionLinks) {
        final collectionId = link['post_id'] as String;
        final coverId = link['cover_post_id'] as String?;
        if (coverId != null) {
          collectionCoverById[collectionId] = coverId;
          coverIds.add(coverId);
        }
      }
      if (coverIds.isNotEmpty) {
        final coverPosts = await _client.from('posts')
            .select('id, content_type, thumbnail_url, media_url')
            .inFilter('id', coverIds);
        if (!AuthService.instance.isCurrentSession(session)) {
          throw StateError('The signed-in account changed while loading collection covers.');
        }
        for (final cover in coverPosts) {
          final coverId = cover['id'] as String;
          final coverType = cover['content_type'] as String? ?? 'post';
          collectionCoverFallbackById[coverId] = videoTypes.contains(coverType)
              ? cover['thumbnail_url'] as String?
              : (cover['thumbnail_url'] as String?) ?? (cover['media_url'] as String?);
        }
        await loadMediaFor(coverIds);
        if (!AuthService.instance.isCurrentSession(session)) {
          throw StateError('The signed-in account changed while loading collection media.');
        }
      }
    }

    final result = <Map<String, dynamic>>[];
    for (final source in rows) {
      final row = Map<String, dynamic>.from(source);
      final type = row['content_type'] as String? ?? 'post';
      final coverId = collectionCoverById[row['id'] as String];
      final mediaOwnerId = coverId ?? row['id'] as String;
      final media = mediaByPost[mediaOwnerId] ?? const <Map<String, dynamic>>[];
      String? path;
      if (type == 'collection' && coverId != null) {
        path = _primaryImagePath(media) ?? collectionCoverFallbackById[coverId];
      } else if (videoTypes.contains(type)) {
        path = row['thumbnail_url'] as String?;
      } else {
        path = _primaryImagePath(media) ??
            (row['thumbnail_url'] as String?) ??
            (row['media_url'] as String?);
      }
      final trimmed = path?.trim();
      if (trimmed != null && trimmed.isNotEmpty) {
        row['thumbnail_url'] = await _signedMediaUrl(trimmed, session);
      } else {
        row['thumbnail_url'] = null;
      }
      result.add(row);
    }
    return result;
  }

  String? _primaryImagePath(List<Map<String, dynamic>> media) {
    final images = media.where((item) => item['media_type'] == 'image').toList();
    if (images.isEmpty) return null;
    final primary = images.where((item) => item['is_primary'] == true);
    final selected = primary.isNotEmpty ? primary.first : images.first;
    return selected['object_path'] as String?;
  }

  Future<String?> _signedMediaUrl(String path, AuthSessionSnapshot session) async {
    if (!AuthService.instance.isCurrentSession(session)) {
      throw StateError('The signed-in account changed while resolving media.');
    }
    final uri = Uri.tryParse(path);
    if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) return path;
    try {
      final url = await _client.storage.from('post-media').createSignedUrl(path, 60 * 60);
      if (!AuthService.instance.isCurrentSession(session)) {
        throw StateError('The signed-in account changed while resolving media.');
      }
      return url;
    } catch (_) {
      if (!AuthService.instance.isCurrentSession(session)) {
        throw StateError('The signed-in account changed while resolving media.');
      }
      return null;
    }
  }
}

enum ProfilePostCategory { works, private, liked, saved }
