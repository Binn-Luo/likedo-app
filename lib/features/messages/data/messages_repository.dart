import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import 'app_notification.dart';

class MessagesRepository {
  Future<List<AppNotification>> fetchNotifications({int limit = 50}) async {
    if (!AppConfig.supabaseConfigured) return [];
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return [];

    final rows = await client
        .from('notifications')
        .select('''
          id,
          recipient_id,
          actor_id,
          kind,
          post_id,
          comment_id,
          is_read,
          created_at,
          actor:profiles!notifications_actor_id_fkey(
            username,
            display_name,
            avatar_url
          ),
          post:posts!notifications_post_id_fkey(title)
        ''')
        .eq('recipient_id', user.id)
        .order('created_at', ascending: false)
        .limit(limit);

    return rows.map(AppNotification.fromMap).toList(growable: false);
  }

  Future<void> markNotificationRead(String notificationId) async {
    final client = _requireClient();
    final user = _requireUser(client);
    await client
        .from('notifications')
        .update({'is_read': true})
        .eq('id', notificationId)
        .eq('recipient_id', user.id);
  }

  Future<void> markAllNotificationsRead() async {
    final client = _requireClient();
    final user = _requireUser(client);
    await client
        .from('notifications')
        .update({'is_read': true})
        .eq('recipient_id', user.id)
        .eq('is_read', false);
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
      throw StateError('Sign in is required.');
    }
    return user;
  }
}
