import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/auth/auth_session_aware_state.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/watch_history_repository.dart';

class WatchHistoryScreen extends StatefulWidget {
  const WatchHistoryScreen({super.key});

  @override
  State<WatchHistoryScreen> createState() => _WatchHistoryScreenState();
}

class _WatchHistoryScreenState extends State<WatchHistoryScreen>
    with AuthSessionAwareState<WatchHistoryScreen> {
  final _repository = WatchHistoryRepository();
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  bool _clearing = false;
  String? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onAuthSessionChanged(AuthSessionChange change) {
    if (!mounted) return;
    _generation++;
    setState(() {
      _items = [];
      _loading = change.currentUserId != null;
      _error = null;
      _clearing = false;
    });
    _load();
  }

  Future<void> _load() async {
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    final generation = ++_generation;
    if (userId == null) {
      if (mounted) setState(() {
        _items = [];
        _loading = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _repository.fetchHistory(expectedUserId: userId);
      if (!mounted ||
          generation != _generation ||
          !AuthService.instance.isCurrentSession(confirmationSession)) {
        return;
      }
      setState(() {
        _items = rows;
        _loading = false;
      });
    } catch (_) {
      if (!mounted ||
          generation != _generation ||
          !AuthService.instance.isCurrentSession(confirmationSession)) {
        return;
      }
      setState(() {
        _loading = false;
        _error = AppStrings.of(context).isZh
            ? '浏览记录加载失败，请稍后重试。'
            : 'Could not load watch history. Please try again.';
      });
    }
  }

  Future<void> _clearHistory() async {
    final confirmationSession = AuthService.instance.sessionSnapshot;
    final userId = confirmationSession.userId;
    if (userId == null || _clearing || _items.isEmpty) return;
    final zh = AppStrings.of(context).isZh;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(zh ? '清空浏览记录？' : 'Clear watch history?'),
        content: Text(
          zh ? '这会删除当前账号的全部浏览记录。' : 'This deletes all watch history for the current account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(zh ? '取消' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(zh ? '清空' : 'Clear'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    // The destructive confirmation belongs to the exact session that opened it.
    // A → B → A is a new session even though the final user ID matches.
    if (!AuthService.instance.isCurrentSession(confirmationSession)) return;
    setState(() => _clearing = true);
    try {
      await _repository.clearHistory(expectedUserId: userId);
      if (!mounted || !AuthService.instance.isCurrentSession(confirmationSession)) return;
      setState(() {
        _items = [];
        _clearing = false;
      });
    } catch (_) {
      if (mounted && AuthService.instance.isCurrentSession(confirmationSession)) {
        setState(() => _clearing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(zh ? '清空失败，请重试。' : 'Could not clear history. Try again.')),
        );
      }
    }
  }

  String _timeLabel(String value, bool zh) {
    final date = DateTime.tryParse(value)?.toLocal();
    if (date == null) return '';
    final difference = DateTime.now().difference(date);
    if (difference.inMinutes < 1) return zh ? '刚刚' : 'Just now';
    if (difference.inHours < 1) {
      return zh ? '${difference.inMinutes} 分钟前' : '${difference.inMinutes}m ago';
    }
    if (difference.inDays < 1) {
      return zh ? '${difference.inHours} 小时前' : '${difference.inHours}h ago';
    }
    if (difference.inDays < 7) {
      return zh ? '${difference.inDays} 天前' : '${difference.inDays}d ago';
    }
    return '${date.year}/${date.month}/${date.day}';
  }

  @override
  Widget build(BuildContext context) {
    final zh = AppStrings.of(context).isZh;
    final signedIn = AuthService.instance.isSignedIn;
    return Scaffold(
      appBar: AppBar(
        title: Text(zh ? '浏览记录' : 'Watch history'),
        actions: [
          if (signedIn && _items.isNotEmpty)
            IconButton(
              tooltip: zh ? '清空记录' : 'Clear history',
              onPressed: _clearing ? null : _clearHistory,
              icon: _clearing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: !signedIn
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.history, size: 48),
                    const SizedBox(height: 12),
                    Text(
                      zh ? '登录后同步查看你的浏览记录' : 'Sign in to sync your watch history',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => requireSignIn(context, reason: 'profile'),
                      child: Text(AppStrings.of(context).login),
                    ),
                  ],
                ),
              ),
            )
          : _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!),
                          TextButton(
                            onPressed: _load,
                            child: Text(zh ? '重试' : 'Retry'),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: _items.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                const SizedBox(height: 120),
                                const Icon(Icons.history, size: 48),
                                const SizedBox(height: 12),
                                Center(child: Text(zh ? '还没有浏览记录' : 'No watch history yet')),
                              ],
                            )
                          : ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              itemCount: _items.length,
                              separatorBuilder: (_, __) => const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final row = _items[index];
                                final post = row['post'] is Map
                                    ? Map<String, dynamic>.from(row['post'] as Map)
                                    : <String, dynamic>{};
                                final author = post['author'] is Map
                                    ? Map<String, dynamic>.from(post['author'] as Map)
                                    : <String, dynamic>{};
                                final displayName = (author['display_name'] as String?)?.trim();
                                final username = author['username'] as String? ?? '';
                                final title = (post['title'] as String?)?.trim();
                                final thumbnail = post['thumbnail_url'] as String?;
                                final postId = row['post_id'] as String?;
                                final type = post['content_type'] as String? ?? 'post';
                                final views = row['view_count'] as num? ?? 1;
                                return ListTile(
                                  onTap: postId == null ? null : () => context.push('/posts/$postId'),
                                  leading: ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: SizedBox(
                                      width: 64,
                                      height: 64,
                                      child: thumbnail?.isNotEmpty == true
                                          ? Image.network(
                                              thumbnail!,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) => const Icon(Icons.play_circle_outline),
                                            )
                                          : ColoredBox(
                                              color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                              child: Icon(
                                                type == 'audio'
                                                    ? Icons.music_note
                                                    : type == 'video' || type == 'short_video'
                                                        ? Icons.play_circle_outline
                                                        : Icons.article_outlined,
                                              ),
                                            ),
                                    ),
                                  ),
                                  title: Text(
                                    title?.isNotEmpty == true
                                        ? title!
                                        : (zh ? '无标题作品' : 'Untitled post'),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text([
                                    if (displayName?.isNotEmpty == true) displayName!,
                                    if (username.isNotEmpty) '@$username',
                                    _timeLabel(row['last_viewed_at'] as String? ?? '', zh),
                                  ].where((value) => value.isNotEmpty).join(' · ')),
                                  trailing: Text(
                                    zh ? '看过 ${views.toInt()} 次' : 'Viewed ${views.toInt()}×',
                                    style: Theme.of(context).textTheme.labelSmall,
                                  ),
                                );
                              },
                            ),
                    ),
    );
  }
}
