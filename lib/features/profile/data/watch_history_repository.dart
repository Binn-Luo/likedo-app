import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/config/app_config.dart';

class WatchHistoryRepository {
  Future<void> recordView(
    String postId, {
    required String expectedUserId,
  }) async {
    if (!AppConfig.supabaseConfigured) return;
    final client = Supabase.instance.client;
    final session = AuthService.instance.sessionSnapshot;
    final user = client.auth.currentUser;
    if (user == null || user.id != expectedUserId || session.userId != expectedUserId) {
      return;
    }
    await client.rpc('record_post_view', params: {'p_post_id': postId});
    _ensureCurrentSession(session);
  }

  Future<List<Map<String, dynamic>>> fetchHistory({
    required String expectedUserId,
    int limit = 100,
  }) async {
    if (!AppConfig.supabaseConfigured) return [];
    final client = Supabase.instance.client;
    final session = AuthService.instance.sessionSnapshot;
    final user = client.auth.currentUser;
    if (user == null || user.id != expectedUserId || session.userId != expectedUserId) {
      throw StateError('The signed-in account changed. Please retry.');
    }
    final rows = await client
        .from('user_watch_history')
        .select('''
          post_id, last_viewed_at, view_count,
          post:posts!inner(
            id, title, content_type, thumbnail_url, created_at,
            author:profiles!posts_author_id_fkey(username, display_name, avatar_url)
          )
        ''')
        .eq('user_id', expectedUserId)
        .order('last_viewed_at', ascending: false)
        .limit(limit);
    _ensureCurrentSession(session);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList(growable: false);
  }

  Future<void> clearHistory({required String expectedUserId}) async {
    if (!AppConfig.supabaseConfigured) return;
    final client = Supabase.instance.client;
    final session = AuthService.instance.sessionSnapshot;
    final user = client.auth.currentUser;
    if (user == null || user.id != expectedUserId || session.userId != expectedUserId) {
      throw StateError('The signed-in account changed. Please retry.');
    }
    await client
        .from('user_watch_history')
        .delete()
        .eq('user_id', expectedUserId);
    _ensureCurrentSession(session);
  }

  void _ensureCurrentSession(AuthSessionSnapshot session) {
    if (!AuthService.instance.isCurrentSession(session)) {
      throw StateError('The signed-in account changed. Please retry.');
    }
  }
}
