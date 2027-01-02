import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/auth/auth_session_aware_state.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../app/tab_refresh_controller.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/app_notification.dart';
import '../data/chat_models.dart';
import '../data/messages_repository.dart';
import 'conversation_screen.dart';

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  static const _categoryKeys = [
    'chat', 'comments', 'likes', 'followers', 'mentions',
    'live', 'shop', 'creator', 'system',
  ];
  int _selectedIndex = 0;
  Map<String, int> _unreadCounts = {};
  String? _activeUserId;
  int _unreadGeneration = 0;
  RealtimeChannel? _notificationChannel;
  AuthSessionSnapshot? _notificationSession;
  Future<void> _notificationCleanup = Future<void>.value();
  int _notificationGeneration = 0;

  @override
  void initState() {
    super.initState();
    _activeUserId = AuthService.instance.currentUser?.id;
    AuthService.instance.addListener(_handleAuthChanged);
    final userId = _activeUserId;
    if (userId != null) {
      _subscribeToNotificationBadges(userId);
      _loadUnreadCounts();
    }
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_handleAuthChanged);
    _removeNotificationSubscription();
    super.dispose();
  }

  void _handleAuthChanged() {
    if (!mounted) return;
    final session = AuthService.instance.sessionSnapshot;
    if (session.userId == _activeUserId &&
        _notificationSession != null &&
        AuthService.instance.isCurrentSession(_notificationSession!)) {
      return;
    }
    _unreadGeneration++;
    _activeUserId = session.userId;
    _removeNotificationSubscription();
    setState(() => _unreadCounts = {});
    final userId = session.userId;
    if (userId != null) {
      _subscribeToNotificationBadges(userId);
      _loadUnreadCounts();
    }
  }

  void _subscribeToNotificationBadges(String userId) {
    if (!AuthService.instance.isConfigured || _notificationChannel != null) return;
    final session = AuthService.instance.sessionSnapshot;
    if (session.userId != userId) return;
    final generation = ++_notificationGeneration;
    unawaited(_attachNotificationChannel(session, userId, generation));
  }

  Future<void> _attachNotificationChannel(
    AuthSessionSnapshot session,
    String userId,
    int generation,
  ) async {
    await _notificationCleanup;
    if (!mounted ||
        generation != _notificationGeneration ||
        !AuthService.instance.isCurrentSession(session) ||
        _notificationChannel != null) return;
    _notificationSession = session;
    void refresh() {
      if (!mounted || !AuthService.instance.isCurrentSession(session)) return;
      unawaited(_loadUnreadCounts());
      TabRefreshController.refresh(3);
    }

    final channel = Supabase.instance.client
        .channel('notification-badges:$userId:${session.revision}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'recipient_id',
            value: userId,
          ),
          callback: (_) => refresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'recipient_id',
            value: userId,
          ),
          callback: (_) => refresh(),
        );
    _notificationChannel = channel;
    channel.subscribe();
  }

  void _removeNotificationSubscription() {
    final channel = _notificationChannel;
    _notificationChannel = null;
    _notificationSession = null;
    _notificationGeneration++;
    if (channel == null || !AuthService.instance.isConfigured) return;
    _notificationCleanup = _notificationCleanup.then((_) async {
      await Supabase.instance.client.removeChannel(channel);
    }).catchError((_) {});
  }

  Future<void> _loadUnreadCounts() async {
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    final generation = ++_unreadGeneration;
    if (userId == null || userId != _activeUserId) return;
    try {
      final counts = await MessagesRepository().fetchUnreadNotificationCounts(
        expectedUserId: userId,
      );
      if (!mounted ||
          generation != _unreadGeneration ||
          !AuthService.instance.isCurrentSession(session)) {
        return;
      }
      setState(() => _unreadCounts = counts);
    } catch (_) {
      // Keep the last known counts visible if a transient refresh fails.
    }
  }

  String _categoryLabel(String key, bool isZh) {
    const zh = {
      'chat': '聊天', 'comments': '评论', 'likes': '赞与收藏',
      'followers': '新粉丝', 'mentions': '@提及', 'live': '直播',
      'shop': '商城', 'creator': '创作者', 'system': '系统通知',
    };
    const en = {
      'chat': 'Chats', 'comments': 'Comments', 'likes': 'Likes & Saves',
      'followers': 'New followers', 'mentions': 'Mentions', 'live': 'Live',
      'shop': 'Shop', 'creator': 'Creator', 'system': 'System',
    };
    return (isZh ? zh : en)[key]!;
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final isZh = strings.isZh;
    return AnimatedBuilder(
      animation: AuthService.instance,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: Text(strings.messages),
            actions: [if (AuthService.instance.isSignedIn && _selectedIndex == 0)
              PopupMenuButton<String>(
                tooltip: isZh ? '新建会话' : 'New conversation',
                onSelected: (value) => value == 'direct'
                    ? _showDirectDialog(context)
                    : _showGroupDialog(context),
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'direct', child: Text(isZh ? '发起私信' : 'New direct message')),
                  PopupMenuItem(value: 'group', child: Text(isZh ? '创建群聊' : 'Create group')),
                ],
                icon: const Icon(Icons.add_comment_outlined),
              )],
          ),
          body: Column(
            children: [
              SizedBox(
                height: 52,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: List.generate(_categoryKeys.length, (index) {
                      final selected = _selectedIndex == index;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => setState(() => _selectedIndex = index),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                            decoration: BoxDecoration(
                              color: selected
                                  ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.09)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _categoryLabel(_categoryKeys[index], isZh),
                                  style: TextStyle(
                                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                                    color: Theme.of(context).colorScheme.onSurface,
                                  ),
                                ),
                                if ((_unreadCounts[_categoryKeys[index]] ?? 0) > 0) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    constraints: const BoxConstraints(minWidth: 18),
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context).colorScheme.error,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      (_unreadCounts[_categoryKeys[index]] ?? 0) > 99
                                          ? '99+'
                                          : (_unreadCounts[_categoryKeys[index]] ?? 0).toString(),
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                            color: Theme.of(context).colorScheme.onError,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: _selectedIndex == 0
                    ? const _ConversationsTab()
                    : _NotificationsTab(category: _categoryKeys[_selectedIndex]),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showDirectDialog(BuildContext context) async {
    final session = AuthService.instance.sessionSnapshot;
    if (session.userId == null) return;
    final controller = TextEditingController();
    final isZh = AppStrings.of(context).isZh;
    final username = await showDialog<String>(context: context, builder: (dialogContext) => AlertDialog(
      title: Text(isZh ? '发起私信' : 'New direct message'),
      content: TextField(controller: controller, autofocus: true, decoration: InputDecoration(labelText: isZh ? '对方用户名' : 'Username', prefixText: '@')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(isZh ? '取消' : 'Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: Text(isZh ? '继续' : 'Continue')),
      ],
    ));
    controller.dispose();
    if (username == null || username.isEmpty || !context.mounted || !AuthService.instance.isCurrentSession(session)) return;
    try {
      final repository = MessagesRepository();
      final profile = await repository.findUserByUsername(username, expectedUserId: session.userId!);
      if (!AuthService.instance.isCurrentSession(session)) return;
      if (profile == null) throw StateError(isZh ? '没有找到该用户。' : 'User not found.');
      final id = await repository.findOrCreateDirectConversation(
        profile['id'] as String,
        expectedUserId: session.userId!,
      );
      if (!context.mounted || !AuthService.instance.isCurrentSession(session)) return;
      final display = (profile['display_name'] as String?)?.trim();
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ConversationScreen(
        conversationId: id,
        title: display?.isNotEmpty == true ? display! : (profile['username'] as String? ?? 'LikeDo user'),
        isGroup: false,
      )));
    } catch (error) {
      if (context.mounted && AuthService.instance.isCurrentSession(session)) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString().replaceFirst('Bad state: ', ''))));
    }
  }

  Future<void> _showGroupDialog(BuildContext context) async {
    final session = AuthService.instance.sessionSnapshot;
    if (session.userId == null) return;
    final title = TextEditingController();
    final members = TextEditingController();
    final isZh = AppStrings.of(context).isZh;
    final values = await showDialog<(String, String)>(context: context, builder: (dialogContext) => AlertDialog(
      title: Text(isZh ? '创建群聊' : 'Create group'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, maxLength: 60, decoration: InputDecoration(labelText: isZh ? '群聊名称' : 'Group name')),
        TextField(controller: members, minLines: 1, maxLines: 3, decoration: InputDecoration(labelText: isZh ? '成员用户名' : 'Member usernames', hintText: isZh ? '多个用户名用逗号分隔' : 'Separate usernames with commas')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(isZh ? '取消' : 'Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, (title.text.trim(), members.text.trim())), child: Text(isZh ? '创建' : 'Create')),
      ],
    ));
    title.dispose();
    members.dispose();
    if (values == null || !context.mounted || !AuthService.instance.isCurrentSession(session)) return;
    final groupTitle = values.$1;
    final usernames = values.$2.split(',').map((v) => v.trim().replaceFirst(RegExp(r'^@'), '')).where((v) => v.isNotEmpty).toSet().toList();
    if (groupTitle.isEmpty || usernames.isEmpty) return;
    try {
      final repository = MessagesRepository();
      final profiles = <Map<String, dynamic>>[];
      for (final username in usernames) {
        final profile = await repository.findUserByUsername(username, expectedUserId: session.userId!);
        if (!AuthService.instance.isCurrentSession(session)) return;
      if (profile == null) throw StateError(isZh ? '没有找到用户：@$username' : 'User not found: @$username');
        profiles.add(profile);
      }
      final id = await repository.createGroupConversation(
        memberIds: profiles.map((p) => p['id'] as String).toList(),
        title: groupTitle,
        expectedUserId: session.userId!,
      );
      if (!context.mounted || !AuthService.instance.isCurrentSession(session)) return;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ConversationScreen(conversationId: id, title: groupTitle, isGroup: true)));
    } catch (error) {
      if (context.mounted && AuthService.instance.isCurrentSession(session)) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString().replaceFirst('Bad state: ', ''))));
    }
  }
}

class _ConversationsTab extends StatefulWidget {
  const _ConversationsTab();
  @override
  State<_ConversationsTab> createState() => _ConversationsTabState();
}

class _ConversationsTabState extends State<_ConversationsTab> with AuthSessionAwareState<_ConversationsTab> {
  final _repository = MessagesRepository();
  List<ConversationSummary> _items = [];
  bool _loading = true;
  String? _error;
  String? _activeUserId;
  int _loadGeneration = 0;
  RealtimeChannel? _channel;
  Future<void> _channelCleanup = Future<void>.value();
  int _channelGeneration = 0;

  @override
  void initState() {
    super.initState();
    _activeUserId = AuthService.instance.currentUser?.id;
    TabRefreshController.listenable(3).addListener(_handleTabReselected);
    if (AuthService.instance.isSignedIn) {
      _subscribeToMessages();
      _load();
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    TabRefreshController.listenable(3).removeListener(_handleTabReselected);
    _removeMessageSubscription();
    super.dispose();
  }

  void _subscribeToMessages() {
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (!AuthService.instance.isConfigured || userId == null || _channel != null) return;
    final generation = ++_channelGeneration;
    unawaited(_attachMessageChannel(session, userId, generation));
  }

  Future<void> _attachMessageChannel(
    AuthSessionSnapshot session,
    String userId,
    int generation,
  ) async {
    await _channelCleanup;
    if (!mounted ||
        generation != _channelGeneration ||
        !isCurrentAuthSession(session) ||
        _channel != null) return;
    final channel = Supabase.instance.client
        .channel('conversation-list:$userId:${session.revision}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          callback: (_) {
            if (mounted && isCurrentAuthSession(session)) _load();
          },
        );
    _channel = channel;
    channel.subscribe();
  }

  void _removeMessageSubscription() {
    final channel = _channel;
    _channel = null;
    _channelGeneration++;
    if (channel == null || !AuthService.instance.isConfigured) return;
    _channelCleanup = _channelCleanup.then((_) async {
      await Supabase.instance.client.removeChannel(channel);
    }).catchError((_) {});
  }

  void _handleTabReselected() {
    if (mounted) _load();
  }

  @override
  void onAuthSessionChanged(AuthSessionChange change) {
    if (!mounted) return;
    final currentUserId = change.currentUserId;
    if (currentUserId != _activeUserId) {
      _loadGeneration++;
      _activeUserId = currentUserId;
      _removeMessageSubscription();
      setState(() {
        _items = [];
        _loading = currentUserId != null;
        _error = null;
      });
      if (currentUserId != null) _subscribeToMessages();
    }
    if (currentUserId != null) {
      _load();
    } else {
      setState(() {
        _items = [];
        _loading = false;
        _error = null;
      });
    }
  }

  Future<void> _load() async {
    final session = AuthService.instance.sessionSnapshot;
    final generation = ++_loadGeneration;
    if (session.userId == null) {
      if (mounted) setState(() { _items = []; _loading = false; _error = null; });
      return;
    }
    final requestedUserId = session.userId;
    if (requestedUserId == null) {
      if (mounted) setState(() { _items = []; _loading = false; _error = null; });
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      final rows = await _repository.fetchConversations(expectedUserId: requestedUserId);
      if (!mounted || generation != _loadGeneration || !isCurrentAuthSession(session)) return;
      setState(() { _items = rows; _loading = false; });
    } catch (_) {
      if (!mounted || generation != _loadGeneration || !isCurrentAuthSession(session)) return;
      setState(() { _loading = false; _error = AppStrings.of(context).isZh ? '会话暂时无法加载。' : 'Conversations could not be loaded.'; });
    }
  }

  Future<void> _open(ConversationSummary item) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ConversationScreen(
      conversationId: item.id, title: item.displayName, isGroup: item.isGroup,
    )));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = AppStrings.of(context).isZh;
    if (!AuthService.instance.isSignedIn) {
      return Center(child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.forum_outlined, size: 48),
          const SizedBox(height: 12),
          Text(isZh ? '登录后即可使用私信和群聊' : 'Sign in to use direct and group chats', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => requireSignIn(context, reason: 'messages'), child: Text(AppStrings.of(context).login)),
        ]),
      ));
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _items.isEmpty) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(_error!), TextButton(onPressed: _load, child: Text(isZh ? '重试' : 'Retry')),
    ]));
    return RefreshIndicator(
      onRefresh: _load,
      child: _items.isEmpty ? ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
        const SizedBox(height: 100), const Icon(Icons.forum_outlined, size: 48),
        const SizedBox(height: 12), Center(child: Text(isZh ? '还没有私信或群聊' : 'No conversations yet')),
        const SizedBox(height: 8), Center(child: Text(isZh ? '点击右上角开始聊天' : 'Tap the top-right button to start chatting')),
      ]) : ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _items.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final item = _items[index];
          return ListTile(
            onTap: () => _open(item),
            leading: CircleAvatar(
              backgroundImage: item.avatarUrl == null ? null : NetworkImage(item.avatarUrl!),
              child: item.avatarUrl == null ? Icon(item.isGroup ? Icons.groups : Icons.person_outline) : null,
            ),
            title: Text(item.displayName),
            subtitle: Text(item.lastMessage?.isNotEmpty == true ? item.lastMessage! : (isZh ? '开始聊天' : 'Start a conversation'), maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: Text('${item.updatedAt.toLocal().month}/${item.updatedAt.toLocal().day}'),
          );
        },
      ),
    );
  }
}

class _NotificationsTab extends StatefulWidget {
  const _NotificationsTab({required this.category});
  final String category;
  @override
  State<_NotificationsTab> createState() => _NotificationsTabState();
}

class _NotificationsTabState extends State<_NotificationsTab> with AuthSessionAwareState<_NotificationsTab> {
  final _repository = MessagesRepository();
  List<AppNotification> _notifications = [];
  List<AppNotification> get _visibleNotifications => _notifications.where((item) => notificationCategoryForKind(item.kind) == widget.category).toList(growable: false);
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _activeUserId;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _activeUserId = AuthService.instance.currentUser?.id;
    TabRefreshController.listenable(3).addListener(_handleTabReselected);
    if (AuthService.instance.isSignedIn) {
      _load();
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    TabRefreshController.listenable(3).removeListener(_handleTabReselected);
    super.dispose();
  }

  void _handleTabReselected() {
    if (mounted) _load();
  }

  @override
  void onAuthSessionChanged(AuthSessionChange change) {
    if (!mounted) return;
    final currentUserId = change.currentUserId;
    if (currentUserId != _activeUserId) {
      _loadGeneration++;
      _activeUserId = currentUserId;
      setState(() {
        _notifications = [];
        _loading = currentUserId != null;
        _busy = false;
        _error = null;
      });
    }
    if (currentUserId != null) {
      _load();
    } else {
      setState(() {
        _notifications = [];
        _loading = false;
        _error = null;
      });
    }
  }

  Future<void> _load() async {
    final session = AuthService.instance.sessionSnapshot;
    final generation = ++_loadGeneration;
    if (session.userId == null) {
      if (mounted) setState(() { _notifications = []; _loading = false; _error = null; });
      return;
    }
    final requestedUserId = session.userId;
    if (requestedUserId == null) {
      if (mounted) setState(() { _notifications = []; _loading = false; _error = null; });
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      final rows = await _repository.fetchNotifications(expectedUserId: requestedUserId);
      if (!mounted || generation != _loadGeneration || !isCurrentAuthSession(session)) return;
      setState(() { _notifications = rows; _loading = false; });
    } catch (_) {
      if (!mounted || generation != _loadGeneration || !isCurrentAuthSession(session)) return;
      setState(() { _loading = false; _error = AppStrings.of(context).isZh ? '通知暂时无法加载。' : 'Notifications could not be loaded.'; });
    }
  }

  Future<void> _markAllRead() async {
    final session = AuthService.instance.sessionSnapshot;
    final requestedUserId = session.userId;
    if (requestedUserId == null || requestedUserId != _activeUserId ||
        _busy || !_notifications.any((item) => !item.isRead)) return;
    setState(() => _busy = true);
    try {
      await _repository.markAllNotificationsRead(expectedUserId: requestedUserId);
      if (!mounted || !isCurrentAuthSession(session)) return;
      setState(() { _notifications = _notifications.map((item) => item.copyWith(isRead: true)).toList(growable: false); });
    } catch (_) {
      if (mounted && isCurrentAuthSession(session)) _showError();
    } finally {
      if (mounted && isCurrentAuthSession(session)) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _markRead(AppNotification item) async {
    final session = AuthService.instance.sessionSnapshot;
    final requestedUserId = session.userId;
    if (item.isRead || requestedUserId == null || requestedUserId != _activeUserId) return;
    try {
      await _repository.markNotificationRead(
        item.id,
        expectedUserId: requestedUserId,
      );
      if (!mounted || !isCurrentAuthSession(session)) return;
      setState(() { _notifications = _notifications.map((n) => n.id == item.id ? n.copyWith(isRead: true) : n).toList(growable: false); });
    } catch (_) {
      if (mounted && isCurrentAuthSession(session)) _showError();
    }
  }

  void _showError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppStrings.of(context).isZh ? '操作失败，请稍后重试。' : 'Action failed. Try again.')));
  }

  String _messageFor(AppNotification item, bool isZh) {
    final actor = item.actorName.isEmpty ? (isZh ? '有人' : 'Someone') : item.actorName;
    switch (item.kind) {
      case 'like': return isZh ? '$actor 赞了你的视频或作品' : '$actor liked your post';
      case 'comment': return isZh ? '$actor 评论了你的作品' : '$actor commented on your post';
      case 'comment_reply': return isZh ? '$actor 回复了你的评论' : '$actor replied to your comment';
      case 'follow': return isZh ? '$actor 关注了你' : '$actor followed you';
      default: return isZh ? '你收到一条系统通知' : 'You received a notification';
    }
  }

  String _timeLabel(DateTime value) {
    final date = value.toLocal();
    final difference = DateTime.now().difference(date);
    if (difference.inMinutes < 1) return 'now';
    if (difference.inHours < 1) return '${difference.inMinutes}m';
    if (difference.inDays < 1) return '${difference.inHours}h';
    if (difference.inDays < 7) return '${difference.inDays}d';
    return '${date.month}/${date.day}';
  }

  @override
  Widget build(BuildContext context) {
    final isZh = AppStrings.of(context).isZh;
    final visibleNotifications = _visibleNotifications;
    final hasUnread = visibleNotifications.any((item) => !item.isRead);
    if (!AuthService.instance.isSignedIn) {
      return Center(child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.notifications_none, size: 48),
          const SizedBox(height: 12),
          Text(isZh ? '登录后查看互动通知' : 'Sign in to view activity notifications', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => requireSignIn(context, reason: 'messages'), child: Text(AppStrings.of(context).login)),
        ]),
      ));
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _notifications.isEmpty) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(_error!), const SizedBox(height: 12),
      FilledButton(onPressed: _load, child: Text(isZh ? '重试' : 'Retry')),
    ]));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
        if (hasUnread) Align(alignment: Alignment.centerRight, child: TextButton(onPressed: _busy ? null : _markAllRead, child: Text(isZh ? '全部标为已读' : 'Mark all as read'))),
        if (visibleNotifications.isEmpty) Padding(
          padding: const EdgeInsets.symmetric(vertical: 90, horizontal: 28),
          child: Column(children: [const Icon(Icons.notifications_none, size: 48), const SizedBox(height: 12), Text(isZh ? '暂时没有新通知' : 'No notifications yet')]),
        ) else for (final item in visibleNotifications) ListTile(
          onTap: () => _markRead(item),
          leading: CircleAvatar(backgroundImage: item.actorAvatarUrl == null ? null : NetworkImage(item.actorAvatarUrl!), child: item.actorAvatarUrl == null ? const Icon(Icons.person_outline) : null),
          title: Text(_messageFor(item, isZh), style: TextStyle(fontWeight: item.isRead ? FontWeight.normal : FontWeight.w700)),
          subtitle: Text([if (item.postTitle?.isNotEmpty == true) item.postTitle!, _timeLabel(item.createdAt)].join(' · ')),
          trailing: item.isRead ? null : const Icon(Icons.circle, color: Colors.redAccent, size: 9),
        ),
      ]),
    );
  }
}