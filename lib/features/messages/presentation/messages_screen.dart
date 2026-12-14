import 'package:flutter/material.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/app_notification.dart';
import '../data/messages_repository.dart';

class MessagesScreen extends StatelessWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return AnimatedBuilder(
      animation: AuthService.instance,
      builder: (context, _) {
        return DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: AppBar(
              title: Text(strings.messages),
              bottom: TabBar(
                tabs: [
                  Tab(text: strings.isZh ? '私信' : 'Messages'),
                  Tab(text: strings.isZh ? '互动通知' : 'Activity'),
                ],
              ),
            ),
            body: const TabBarView(
              children: [
                _ConversationPlaceholder(),
                _NotificationsTab(),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ConversationPlaceholder extends StatelessWidget {
  const _ConversationPlaceholder();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthService.instance,
      builder: (context, _) {
        final strings = AppStrings.of(context);
        final isSignedIn = AuthService.instance.isSignedIn;
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.forum_outlined, size: 48),
                const SizedBox(height: 12),
                Text(
                  isSignedIn
                      ? (strings.isZh ? '私信会话正在接入' : 'Private conversations are being connected')
                      : (strings.isZh ? '登录后即可使用私信' : 'Sign in to use private messages'),
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  strings.isZh
                      ? '你可以继续浏览其他页面；登录后即可使用私信和群聊。'
                      : 'You can keep browsing as a guest. Sign in to use direct and group chats.',
                  textAlign: TextAlign.center,
                ),
                if (!isSignedIn) ...[
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => requireSignIn(context, reason: 'messages'),
                    child: Text(strings.login),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _NotificationsTab extends StatefulWidget {
  const _NotificationsTab();

  @override
  State<_NotificationsTab> createState() => _NotificationsTabState();
}

class _NotificationsTabState extends State<_NotificationsTab> {
  final _repository = MessagesRepository();
  List<AppNotification> _notifications = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    AuthService.instance.addListener(_handleAuthChanged);
    if (AuthService.instance.isSignedIn) {
      _load();
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_handleAuthChanged);
    super.dispose();
  }

  void _handleAuthChanged() {
    if (!mounted) return;
    if (AuthService.instance.isSignedIn) {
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
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _repository.fetchNotifications();
      if (!mounted) return;
      setState(() {
        _notifications = rows;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = AppStrings.of(context).isZh
            ? '通知暂时无法加载。'
            : 'Notifications could not be loaded.';
      });
    }
  }

  Future<void> _markAllRead() async {
    if (_busy || !_notifications.any((item) => !item.isRead)) return;
    setState(() => _busy = true);
    try {
      await _repository.markAllNotificationsRead();
      if (!mounted) return;
      setState(() {
        _notifications = _notifications
            .map((item) => item.copyWith(isRead: true))
            .toList(growable: false);
      });
    } catch (_) {
      _showError();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _markRead(AppNotification notification) async {
    if (notification.isRead) return;
    try {
      await _repository.markNotificationRead(notification.id);
      if (!mounted) return;
      setState(() {
        _notifications = _notifications
            .map((item) => item.id == notification.id
                ? item.copyWith(isRead: true)
                : item)
            .toList(growable: false);
      });
    } catch (_) {
      _showError();
    }
  }

  void _showError() {
    if (!mounted) return;
    final isZh = AppStrings.of(context).isZh;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(isZh ? '操作失败，请稍后重试。' : 'Action failed. Try again.'),
      ),
    );
  }

  String _messageFor(AppNotification notification, bool isZh) {
    final actor = notification.actorName.isEmpty
        ? (isZh ? '有人' : 'Someone')
        : notification.actorName;
    switch (notification.kind) {
      case 'like':
        return isZh ? '$actor 赞了你的视频或作品' : '$actor liked your post';
      case 'comment':
        return isZh ? '$actor 评论了你的作品' : '$actor commented on your post';
      case 'comment_reply':
        return isZh ? '$actor 回复了你的评论' : '$actor replied to your comment';
      case 'follow':
        return isZh ? '$actor 关注了你' : '$actor followed you';
      default:
        return isZh ? '你收到一条系统通知' : 'You received a notification';
    }
  }

  String _timeLabel(DateTime value) {
    final date = value.toLocal();
    final now = DateTime.now();
    final difference = now.difference(date);
    if (difference.inMinutes < 1) return 'now';
    if (difference.inHours < 1) return '${difference.inMinutes}m';
    if (difference.inDays < 1) return '${difference.inHours}h';
    if (difference.inDays < 7) return '${difference.inDays}d';
    return '${date.month}/${date.day}';
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final isZh = strings.isZh;
    final hasUnread = _notifications.any((item) => !item.isRead);

    if (!AuthService.instance.isSignedIn) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.notifications_none, size: 48),
              const SizedBox(height: 12),
              Text(
                isZh ? '登录后查看互动通知' : 'Sign in to view activity notifications',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => requireSignIn(context, reason: 'messages'),
                child: Text(strings.login),
              ),
            ],
          ),
        ),
      );
    }

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && _notifications.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _load,
              child: Text(isZh ? '重试' : 'Retry'),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (hasUnread)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _busy ? null : _markAllRead,
                child: Text(isZh ? '全部标为已读' : 'Mark all as read'),
              ),
            ),
          if (_notifications.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 90, horizontal: 28),
              child: Column(
                children: [
                  const Icon(Icons.notifications_none, size: 48),
                  const SizedBox(height: 12),
                  Text(isZh ? '暂时没有新通知' : 'No notifications yet'),
                ],
              ),
            )
          else
            for (final notification in _notifications)
              ListTile(
                onTap: () => _markRead(notification),
                leading: CircleAvatar(
                  backgroundImage: notification.actorAvatarUrl == null
                      ? null
                      : NetworkImage(notification.actorAvatarUrl!),
                  child: notification.actorAvatarUrl == null
                      ? const Icon(Icons.person_outline)
                      : null,
                ),
                title: Text(
                  _messageFor(notification, isZh),
                  style: TextStyle(
                    fontWeight: notification.isRead
                        ? FontWeight.normal
                        : FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  [
                    if (notification.postTitle?.isNotEmpty == true)
                      notification.postTitle!,
                    _timeLabel(notification.createdAt),
                  ].join(' · '),
                ),
                trailing: notification.isRead
                    ? null
                    : const Icon(Icons.circle, color: Colors.redAccent, size: 9),
              ),
        ],
      ),
    );
  }
}
