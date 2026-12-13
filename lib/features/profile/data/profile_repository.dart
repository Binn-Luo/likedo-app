import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';

class ProfileRepository {
  SupabaseClient get _client {
    if (!AppConfig.supabaseConfigured) throw StateError('Supabase has not been configured.');
    return Supabase.instance.client;
  }

  User get _user {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in is required.');
    return user;
  }

  Future<Map<String, dynamic>?> fetchProfile() async {
    final user = _user;
    return await _client.from('profiles')
        .select('id, username, display_name, avatar_url, bio, created_at')
        .eq('id', user.id).maybeSingle();
  }

  Future<Map<String, dynamic>> fetchStats() async {
    final user = _user;
    final result = await _client.rpc('get_profile_social_stats', params: {'target_user_id': user.id});
    final row = result is List && result.isNotEmpty
        ? Map<String, dynamic>.from(result.first as Map)
        : <String, dynamic>{};
    final followers = await _client.from('follows')
        .select('follower_id').eq('following_id', user.id);
    final following = await _client.from('follows')
        .select('following_id').eq('follower_id', user.id);
    final followerIds = followers.map((item) => item['follower_id'] as String).toSet();
    final followingIds = following.map((item) => item['following_id'] as String).toSet();
    final mutualCount = followerIds.intersection(followingIds).length;
    return {
      'followers': row['followers_count'] ?? followerIds.length,
      'following': row['following_count'] ?? followingIds.length,
      'mutual': mutualCount,
      'likes': row['public_likes_count'] ?? 0,
    };
  }

  Future<void> updateProfile({required String displayName, required String bio}) async {
    final user = _user;
    final name = displayName.trim();
    final description = bio.trim();
    if (name.length > 40 || description.length > 300) {
      throw ArgumentError('Profile text is too long.');
    }
    await _client.from('profiles').update({
      'display_name': name.isEmpty ? null : name,
      'bio': description,
    }).eq('id', user.id);
  }

  Future<List<Map<String, dynamic>>> fetchPosts(ProfilePostCategory category) async {
    final user = _user;
    switch (category) {
      case ProfilePostCategory.works:
        final rows = await _client.from('posts')
            .select('id, title, content_type, created_at, visibility')
            .eq('author_id', user.id)
            .neq('visibility', 'private')
            .order('created_at', ascending: false).limit(60);
        return rows.cast<Map<String, dynamic>>();
      case ProfilePostCategory.private:
        final rows = await _client.from('posts')
            .select('id, title, content_type, created_at, visibility')
            .eq('author_id', user.id).eq('visibility', 'private')
            .order('created_at', ascending: false).limit(60);
        return rows.cast<Map<String, dynamic>>();
      case ProfilePostCategory.liked:
        final rows = await _client.from('post_likes').select('''
          post:posts!post_likes_post_id_fkey(id, title, content_type, created_at, visibility)
        ''').eq('user_id', user.id).order('created_at', ascending: false).limit(60);
        return rows.map((row) => row['post']).whereType<Map<String, dynamic>>().toList(growable: false);
      case ProfilePostCategory.saved:
        final rows = await _client.from('bookmarks').select('''
          post:posts!bookmarks_post_id_fkey(id, title, content_type, created_at, visibility)
        ''').eq('user_id', user.id).order('created_at', ascending: false).limit(60);
        return rows.map((row) => row['post']).whereType<Map<String, dynamic>>().toList(growable: false);
    }
  }
}

enum ProfilePostCategory { works, private, liked, saved }
