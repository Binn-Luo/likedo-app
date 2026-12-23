import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../../../core/auth/auth_service.dart';
import 'app_notification.dart';
import 'chat_models.dart';

class MessagesRepository {
  bool _perMemberReadReceiptsAvailable = false;

  Future<List<AppNotification>> fetchNotifications({
    int limit = 50,
    required String expectedUserId,
  }) async {
    if (!AppConfig.supabaseConfigured) return [];
    final client = Supabase.instance.client;
    final session = AuthService.instance.sessionSnapshot;
    final user = client.auth.currentUser;
    if (user == null) throw StateError('Sign in is required.');
    _ensureExpectedUser(session, user, expectedUserId);
    final rows = await client.from('notifications').select('''
      id, recipient_id, actor_id, kind, post_id, comment_id, is_read, created_at,
      actor:profiles!notifications_actor_id_fkey(username, display_name, avatar_url),
      post:posts!notifications_post_id_fkey(title)
    ''').eq('recipient_id', user.id).order('created_at', ascending: false).limit(limit);
    _ensureCurrentSession(session);
    return rows.map(AppNotification.fromMap).toList(growable: false);
  }

  Future<Map<String, int>> fetchUnreadNotificationCounts({
    required String expectedUserId,
  }) async {
    if (!AppConfig.supabaseConfigured) return const {};
    final client = Supabase.instance.client;
    final session = AuthService.instance.sessionSnapshot;
    final user = client.auth.currentUser;
    if (user == null) throw StateError('Sign in is required.');
    _ensureExpectedUser(session, user, expectedUserId);
    final rows = await client
        .from('notifications')
        .select('kind')
        .eq('recipient_id', expectedUserId)
        .eq('is_read', false)
        .order('created_at', ascending: false)
        .limit(1000);
    _ensureCurrentSession(session);
    final counts = <String, int>{};
    for (final row in rows) {
      final category = notificationCategoryForKind(row['kind'] as String? ?? 'system');
      counts.update(category, (value) => value + 1, ifAbsent: () => 1);
    }
    return counts;
  }

  Future<List<ConversationSummary>> fetchConversations({
    required String expectedUserId,
  }) async {
    final client = _requireClient();
    final session = AuthService.instance.sessionSnapshot;
    final user = _requireUser(client);
    _ensureExpectedUser(session, user, expectedUserId);
    try {
      final rows = await client.rpc('get_conversation_summaries') as List<dynamic>;
      _ensureCurrentSession(session);
      return rows.map((value) {
        final row = Map<String, dynamic>.from(value as Map);
        final rawMembers = row['other_members'];
        final others = rawMembers is List
            ? rawMembers
                .whereType<Map>()
                .map((member) => Map<String, dynamic>.from(member))
                .toList(growable: false)
            : <Map<String, dynamic>>[];
        String profileName(Map<String, dynamic> profile) {
          final display = (profile['display_name'] as String?)?.trim();
          return display?.isNotEmpty == true
              ? display!
              : (profile['username'] as String? ?? '');
        }

        final isGroup = row['is_group'] as bool? ?? false;
        final title = (row['title'] as String?)?.trim();
        final name = isGroup
            ? (title?.isNotEmpty == true
                ? title!
                : others.map(profileName).where((value) => value.isNotEmpty).join(', '))
            : (others.isEmpty ? 'LikeDo user' : profileName(others.first));
        return ConversationSummary(
          id: row['id'] as String,
          isGroup: isGroup,
          title: row['title'] as String?,
          displayName: name.isEmpty ? 'LikeDo' : name,
          avatarUrl: !isGroup && others.isNotEmpty
              ? others.first['avatar_url'] as String?
              : null,
          lastMessage: row['last_message'] as String?,
          updatedAt: DateTime.tryParse(row['updated_at'] as String? ?? '') ??
              DateTime.fromMillisecondsSinceEpoch(0),
        );
      }).toList(growable: false);
    } on PostgrestException catch (error) {
      // The production migration is intentionally not deployed automatically.
      // Preserve the current query path until the RPC exists in that schema.
      final missingRpc = error.code == '42883' ||
          error.code == 'PGRST202' ||
          error.message.toLowerCase().contains('get_conversation_summaries');
      if (!missingRpc) rethrow;
      _ensureCurrentSession(session);
      return _fetchConversationsLegacy(client, user, session);
    }
  }

  Future<List<ConversationSummary>> _fetchConversationsLegacy(
    SupabaseClient client,
    User user,
    AuthSessionSnapshot session,
  ) async {
    final memberships = await client.from('conversation_members')
        .select('conversation_id').eq('user_id', user.id);
    _ensureCurrentSession(session);
    final ids = memberships.map((row) => row['conversation_id'] as String)
        .toSet().toList(growable: false);
    if (ids.isEmpty) return [];

    final conversations = await client.from('conversations')
        .select('id, is_group, title, updated_at').inFilter('id', ids);
    _ensureCurrentSession(session);
    final members = await client.from('conversation_members').select('''
      conversation_id, user_id,
      profile:profiles!conversation_members_user_id_fkey(username, display_name, avatar_url)
    ''').inFilter('conversation_id', ids);
    _ensureCurrentSession(session);
    final latestRows = await Future.wait(ids.map((conversationId) async {
      return await client.from('messages')
          .select('conversation_id, content, created_at')
          .eq('conversation_id', conversationId)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
    }));
    _ensureCurrentSession(session);
    final recentMessages = latestRows.whereType<Map<String, dynamic>>();

    final membersByConversation = <String, List<Map<String, dynamic>>>{};
    for (final row in members) {
      final id = row['conversation_id'] as String;
      membersByConversation.putIfAbsent(id, () => []).add(row);
    }
    final latestByConversation = <String, Map<String, dynamic>>{};
    for (final row in recentMessages) {
      latestByConversation.putIfAbsent(row['conversation_id'] as String, () => row);
    }

    final result = <ConversationSummary>[];
    for (final row in conversations) {
      final id = row['id'] as String;
      final isGroup = row['is_group'] as bool? ?? false;
      final others = (membersByConversation[id] ?? [])
          .where((member) => member['user_id'] != user.id)
          .map((member) => member['profile'])
          .whereType<Map<String, dynamic>>().toList(growable: false);
      String profileName(Map<String, dynamic> profile) {
        final display = (profile['display_name'] as String?)?.trim();
        return display?.isNotEmpty == true ? display! : (profile['username'] as String? ?? '');
      }
      final title = (row['title'] as String?)?.trim();
      final name = isGroup
          ? (title?.isNotEmpty == true ? title! : others.map(profileName).where((value) => value.isNotEmpty).join(', '))
          : (others.isEmpty ? 'LikeDo user' : profileName(others.first));
      final latest = latestByConversation[id];
      result.add(ConversationSummary(
        id: id,
        isGroup: isGroup,
        title: row['title'] as String?,
        displayName: name.isEmpty ? 'LikeDo' : name,
        avatarUrl: !isGroup && others.isNotEmpty ? others.first['avatar_url'] as String? : null,
        lastMessage: latest?['content'] as String?,
        updatedAt: DateTime.tryParse(row['updated_at'] as String? ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
      ));
    }
    result.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return result;
  }

  Future<Map<String, dynamic>?> findUserByUsername(
    String value, {
    required String expectedUserId,
  }) async {
    final client = _requireClient();
    final session = AuthService.instance.sessionSnapshot;
    final user = _requireUser(client);
    _ensureExpectedUser(session, user, expectedUserId);
    final username = value.trim().replaceFirst(RegExp(r'^@'), '');
    if (username.isEmpty) return null;
    final profile = await client.from('profiles')
        .select('id, username, display_name, avatar_url')
        .eq('username', username).maybeSingle();
    _ensureCurrentSession(session);
    return profile;
  }

  Future<String> findOrCreateDirectConversation(
    String otherUserId, {
    required String expectedUserId,
  }) async {
    final client = _requireClient();
    final session = AuthService.instance.sessionSnapshot;
    final user = _requireUser(client);
    _ensureExpectedUser(session, user, expectedUserId);
    final conversationId = await client.rpc(
      'find_or_create_direct_conversation',
      params: {'other_user_id': otherUserId},
    ) as String;
    _ensureCurrentSession(session);
    return conversationId;
  }

  Future<String> createGroupConversation({
    required List<String> memberIds,
    required String title,
    required String expectedUserId,
  }) async {
    final client = _requireClient();
    final session = AuthService.instance.sessionSnapshot;
    final user = _requireUser(client);
    _ensureExpectedUser(session, user, expectedUserId);
    final conversationId = await client.rpc('create_group_conversation', params: {
      'member_ids': memberIds,
      'group_title': title.trim(),
    }) as String;
    _ensureCurrentSession(session);
    return conversationId;
  }

  Future<List<ChatMessage>> fetchMessages(
    String conversationId, {
    int limit = 200,
    required String expectedUserId,
  }) async {
    final client = _requireClient();
    final session = AuthService.instance.sessionSnapshot;
    final user = _requireUser(client);
    _ensureExpectedUser(session, user, expectedUserId);
    final rows = await client.from('messages').select('''
      id, conversation_id, sender_id, content, created_at, read_at,
      sender:profiles!messages_sender_id_fkey(username, display_name)
    ''').eq('conversation_id', conversationId)
        // Fetch the newest page first. Ascending + LIMIT 200 returned the
        // oldest messages and silently hid the latest part of long chats.
        .order('created_at', ascending: false).limit(limit);
    _ensureCurrentSession(session);
    final messages = chatMessagesFromNewestFirst(rows);
    try {
      final memberships = await client.from('conversation_members')
          .select('user_id, last_read_at, joined_at')
          .eq('conversation_id', conversationId);
      _ensureCurrentSession(session);
      _perMemberReadReceiptsAvailable = true;
      return applyConversationReadPositions(
        messages: messages,
        memberships: memberships,
        currentUserId: user.id,
      );
    } on PostgrestException catch (error) {
      // Keep the existing production app working until the candidate migration
      // is deliberately applied. Do not fall back to the old global read_at RPC.
      final missingColumn = error.code == '42703' ||
          error.code == 'PGRST204' ||
          error.message.toLowerCase().contains('last_read_at');
      if (!missingColumn) rethrow;
      _ensureCurrentSession(session);
      _perMemberReadReceiptsAvailable = false;
      return messages.map((message) => message.withReadCounts(
        readCount: 0,
        readerCount: 0,
        readReceiptAvailable: false,
      )).toList(growable: false);
    }
  }

  Future<void> sendMessage(
    String conversationId,
    String content, {
    required String expectedUserId,
  }) async {
    final client = _requireClient();
    final session = AuthService.instance.sessionSnapshot;
    final user = _requireUser(client);
    _ensureExpectedUser(session, user, expectedUserId);
    final value = content.trim();
    if (value.isEmpty) return;
    if (value.length > 5000) throw ArgumentError('Messages cannot exceed 5000 characters.');
    await client.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': expectedUserId,
      'content': value,
    });
    _ensureCurrentSession(session);
  }

  Future<void> markConversationRead(
    String conversationId, {
    required String expectedUserId,
  }) async {
    if (!_perMemberReadReceiptsAvailable) return;
    final client = _requireClient();
    final session = AuthService.instance.sessionSnapshot;
    final user = _requireUser(client);
    _ensureExpectedUser(session, user, expectedUserId);
    await client.rpc('mark_conversation_read', params: {'target_conversation_id': conversationId});
    _ensureCurrentSession(session);
  }

  Future<void> markNotificationRead(
    String notificationId, {
    required String expectedUserId,
  }) async {
    final client = _requireClient();
    final session = AuthService.instance.sessionSnapshot;
    final user = _requireUser(client);
    _ensureExpectedUser(session, user, expectedUserId);
    await client.from('notifications').update({'is_read': true})
        .eq('id', notificationId).eq('recipient_id', expectedUserId);
    _ensureCurrentSession(session);
  }

  Future<void> markAllNotificationsRead({required String expectedUserId}) async {
    final client = _requireClient();
    final session = AuthService.instance.sessionSnapshot;
    final user = _requireUser(client);
    _ensureExpectedUser(session, user, expectedUserId);
    await client.from('notifications').update({'is_read': true})
        .eq('recipient_id', expectedUserId).eq('is_read', false);
    _ensureCurrentSession(session);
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

  void _ensureCurrentSession(AuthSessionSnapshot session) {
    if (!AuthService.instance.isCurrentSession(session)) {
      throw StateError('The signed-in account changed. Please retry.');
    }
  }

  SupabaseClient _requireClient() {
    if (!AppConfig.supabaseConfigured) throw StateError('Supabase has not been configured.');
    return Supabase.instance.client;
  }

  User _requireUser(SupabaseClient client) {
    final user = client.auth.currentUser;
    if (user == null) throw StateError('Sign in is required.');
    return user;
  }
}