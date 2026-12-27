import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/config/app_config.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../../home/data/feed_post.dart';
import '../../home/data/feed_repository.dart';
import '../../messages/data/messages_repository.dart';
import '../../messages/presentation/conversation_screen.dart';
import '../data/profile_repository.dart';

class PublicProfileScreen extends StatefulWidget {
  const PublicProfileScreen({super.key, required this.userId});

  final String userId;

  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  final _profiles = ProfileRepository();
  final _feed = FeedRepository();
  Map<String, dynamic>? _profile;
  Map<String, dynamic> _stats = {};
  List<FeedPost> _posts = [];
  bool _loading = true;
  bool _followingBusy = false;
  String? _error;
  int _generation = 0;
  String? _activeUserId;

  bool get _isOwnProfile =>
      AuthService.instance.currentUser?.id == widget.userId;

  @override
  void initState() {
    super.initState();
    _activeUserId = AuthService.instance.currentUser?.id;
    AuthService.instance.addListener(_onAuthChanged);
    _load();
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() {
    if (!mounted) return;
    final currentUserId = AuthService.instance.currentUser?.id;
    // AuthService also notifies on token refresh. Only identity changes should
    // invalidate viewer-specific state or cancel an in-flight Follow action.
    if (currentUserId == _activeUserId) return;
    _activeUserId = currentUserId;
    if (_isOwnProfile) {
      context.go('/profile');
      return;
    }
    // Follow state and an in-flight action belong to the previous viewer.
    // Clear them synchronously so A's relationship state cannot appear in B's
    // session or leave B's Follow button permanently busy.
    setState(() {
      _followingBusy = false;
      _stats = ProfileRepository.clearViewerRelationship(_stats);
    });
    _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final session = AuthService.instance.sessionSnapshot;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final values = await Future.wait<dynamic>([
        _profiles.fetchPublicProfile(widget.userId),
        _profiles.fetchPublicStats(widget.userId),
        _feed.fetchPublicPostsByAuthor(widget.userId),
      ]);
      if (!mounted ||
          generation != _generation ||
          !AuthService.instance.isCurrentIdentity(session)) {
        return;
      }
      final profile = values[0] as Map<String, dynamic>?;
      if (profile == null) {
        setState(() {
          _profile = null;
          _stats = {};
          _posts = [];
          _loading = false;
          _error = AppStrings.of(context).isZh
              ? '该用户不存在或资料暂不可用。'
              : 'This profile is unavailable.';
        });
        return;
      }
      setState(() {
        _profile = profile;
        _stats = values[1] as Map<String, dynamic>;
        _posts = values[2] as List<FeedPost>;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = AppStrings.of(context).isZh
            ? '主页加载失败，请稍后重试。'
            : 'Could not load this profile. Please try again.';
      });
    }
  }

  Future<void> _toggleFollow() async {
    if (_followingBusy || _isOwnProfile) return;
    if (!AuthService.instance.isSignedIn) {
      final allowed = await requireSignIn(context, reason: 'follow');
      if (!allowed || !mounted) return;
    }
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (userId == null || userId == widget.userId) return;

    setState(() => _followingBusy = true);
    try {
      final following = await _feed.toggleFollow(
        widget.userId,
        expectedUserId: userId,
      );
      if (!mounted || !AuthService.instance.isCurrentSession(session)) return;
      setState(() {
        _stats = {
          ..._stats,
          'viewerFollowsTarget': following,
          'followers': ((_stats['followers'] as int? ?? 0) +
                  (following ? 1 : -1))
              .clamp(0, 1 << 31),
        };
      });
    } catch (_) {
      if (mounted && AuthService.instance.isCurrentSession(session)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppStrings.of(context).isZh
                  ? '操作失败，请稍后重试。'
                  : 'Action failed. Please try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted && AuthService.instance.isCurrentSession(session)) {
        setState(() => _followingBusy = false);
      }
    }
  }

  Future<void> _messageUser() async {
    if (!AuthService.instance.isSignedIn) {
      final allowed = await requireSignIn(context, reason: 'messages');
      if (!allowed || !mounted) return;
    }
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (userId == null || userId == widget.userId) return;
    try {
      final conversationId = await MessagesRepository().findOrCreateDirectConversation(
        widget.userId,
        expectedUserId: userId,
      );
      if (!mounted || !AuthService.instance.isCurrentSession(session)) return;
      final displayName = (_profile?['display_name'] as String?)?.trim();
      final username = _profile?['username'] as String? ?? '';
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ConversationScreen(
          conversationId: conversationId,
          title: displayName?.isNotEmpty == true ? displayName! : '@$username',
          isGroup: false,
        ),
      ));
    } catch (_) {
      if (mounted && AuthService.instance.isCurrentSession(session)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppStrings.of(context).isZh
                  ? '暂时无法发起私信，请稍后重试。'
                  : 'Could not start this conversation. Please try again.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = AppStrings.of(context).isZh;
    final profile = _profile;
    final displayName = (profile?['display_name'] as String?)?.trim();
    final username = profile?['username'] as String? ?? '';
    final avatar = profile?['avatar_url'] as String?;
    final bio = profile?['bio'] as String? ?? '';
    final following = _stats['viewerFollowsTarget'] == true;

    return Scaffold(
      appBar: AppBar(
        title: Text(displayName?.isNotEmpty == true ? displayName! : '@$username'),
      ),
      body: !AppConfig.supabaseConfigured
          ? Center(child: Text(zh ? '服务暂不可用。' : 'Service unavailable.'))
          : _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _load,
                            child: Text(zh ? '重试' : 'Retry'),
                          ),
                        ],
                      ),
                    )
                  : profile == null
                      ? const SizedBox.shrink()
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: CustomScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            slivers: [
                              SliverToBoxAdapter(
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          CircleAvatar(
                                            radius: 42,
                                            backgroundImage: avatar?.isNotEmpty == true
                                                ? NetworkImage(avatar!)
                                                : null,
                                            child: avatar?.isNotEmpty == true
                                                ? null
                                                : const Icon(Icons.person_outline, size: 38),
                                          ),
                                          const SizedBox(width: 22),
                                          Expanded(
                                            child: Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                                              children: [
                                                _ProfileStat(
                                                  value: _stats['posts'] ?? 0,
                                                  label: zh ? '作品' : 'Posts',
                                                ),
                                                _ProfileStat(
                                                  value: _stats['followers'] ?? 0,
                                                  label: zh ? '粉丝' : 'Followers',
                                                ),
                                                _ProfileStat(
                                                  value: _stats['following'] ?? 0,
                                                  label: zh ? '关注' : 'Following',
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 14),
                                      Text(
                                        displayName?.isNotEmpty == true ? displayName! : '@$username',
                                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      if (username.isNotEmpty)
                                        Text('@$username', style: Theme.of(context).textTheme.bodySmall),
                                      if (bio.trim().isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Text(bio),
                                      ],
                                      const SizedBox(height: 14),
                                      if (!_isOwnProfile)
                                        Row(
                                          children: [
                                            Expanded(
                                              child: FilledButton(
                                                onPressed: _followingBusy ? null : _toggleFollow,
                                                child: _followingBusy
                                                    ? const SizedBox(
                                                        width: 18,
                                                        height: 18,
                                                        child: CircularProgressIndicator(strokeWidth: 2),
                                                      )
                                                    : Text(
                                                        following
                                                            ? (zh ? '已关注' : 'Following')
                                                            : (zh ? '关注' : 'Follow'),
                                                      ),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: OutlinedButton.icon(
                                                onPressed: _messageUser,
                                                icon: const Icon(Icons.chat_bubble_outline, size: 18),
                                                label: Text(zh ? '私信' : 'Message'),
                                              ),
                                            ),
                                          ],
                                        ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Text(
                                            zh ? '获赞 ${_stats['likes'] ?? 0}' : 'Likes ${_stats['likes'] ?? 0}',
                                            style: Theme.of(context).textTheme.bodySmall,
                                          ),
                                          if (_stats['viewerFollowsTarget'] == true &&
                                              _stats['targetFollowsViewer'] == true) ...[
                                            const SizedBox(width: 14),
                                            Text(
                                              zh ? '互相关注' : 'Follow each other',
                                              style: Theme.of(context).textTheme.bodySmall,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SliverToBoxAdapter(child: Divider(height: 1)),
                              if (_posts.isEmpty)
                                SliverFillRemaining(
                                  hasScrollBody: false,
                                  child: Center(
                                    child: Text(zh ? '暂无公开作品' : 'No public posts yet'),
                                  ),
                                )
                              else
                                SliverPadding(
                                  padding: const EdgeInsets.all(3),
                                  sliver: SliverGrid(
                                    delegate: SliverChildBuilderDelegate(
                                      (context, index) {
                                        final post = _posts[index];
                                        final image = post.thumbnailUrl ??
                                            (post.contentType == 'image' ||
                                                    post.contentType == 'image_text'
                                                ? post.mediaUrl
                                                : null);
                                        return InkWell(
                                          onTap: () => context.push('/posts/${post.id}'),
                                          child: Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              if (image?.isNotEmpty == true)
                                                Image.network(
                                                  image!,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, __, ___) => const ColoredBox(
                                                    color: Colors.black12,
                                                    child: Icon(Icons.image_not_supported_outlined),
                                                  ),
                                                )
                                              else
                                                ColoredBox(
                                                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                                  child: Icon(
                                                    post.contentType == 'audio'
                                                        ? Icons.music_note
                                                        : post.contentType == 'live'
                                                            ? Icons.live_tv
                                                            : Icons.article_outlined,
                                                  ),
                                                ),
                                              if (post.contentType == 'video' ||
                                                  post.contentType == 'short_video')
                                                const Positioned(
                                                  right: 6,
                                                  top: 6,
                                                  child: Icon(Icons.play_circle_fill, color: Colors.white),
                                                ),
                                            ],
                                          ),
                                        );
                                      },
                                      childCount: _posts.length,
                                    ),
                                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 3,
                                      crossAxisSpacing: 3,
                                      mainAxisSpacing: 3,
                                      childAspectRatio: 0.82,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
    );
  }
}

class _ProfileStat extends StatelessWidget {
  const _ProfileStat({required this.value, required this.label});

  final Object value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          '$value',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 3),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
