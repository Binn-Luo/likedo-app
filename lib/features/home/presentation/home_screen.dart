import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/config/app_config.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/feed_post.dart';
import '../data/feed_repository.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _repository = FeedRepository();
  final _scrollController = ScrollController();

  int _channel = 0;
  bool _showCategories = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  int _requestToken = 0;
  List<FeedPost> _posts = [];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    AuthService.instance.addListener(_handleAuthStateChanged);
    _loadPage(reset: true);
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_handleAuthStateChanged);
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    super.dispose();
  }

  void _handleAuthStateChanged() {
    if (!mounted || _channel != 2 || AuthService.instance.isSignedIn) return;

    // Do not leave one account's personalized feed visible after sign-out.
    _requestToken++;
    setState(() {
      _posts = [];
      _loading = false;
      _loadingMore = false;
      _hasMore = false;
      _error = null;
    });
  }

  void _handleScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.extentAfter < 560) {
      _loadPage();
    }
  }

  FeedChannel get _selectedFeedChannel {
    switch (_channel) {
      case 2:
        return FeedChannel.following;
      case 3:
        return FeedChannel.live;
      default:
        return _channel == 1 ? FeedChannel.recommended : FeedChannel.all;
    }
  }

  Future<void> _loadPage({bool reset = false}) async {
    if (_channel == 4 || _channel == 5) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
      return;
    }

    if (!AppConfig.supabaseConfigured) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
          _error = null;
        });
      }
      return;
    }

    if (_channel == 2 && !AuthService.instance.isSignedIn) {
      if (mounted) {
        setState(() {
          _posts = [];
          _loading = false;
          _loadingMore = false;
          _hasMore = false;
        });
      }
      return;
    }

    if ((!reset && _loadingMore) || (_loading && !reset) || (!_hasMore && !reset)) {
      return;
    }

    final token = reset ? ++_requestToken : _requestToken;
    final offset = reset ? 0 : _posts.length;

    if (mounted) {
      setState(() {
        if (reset) {
          _loading = true;
          _loadingMore = false;
          _error = null;
          _hasMore = true;
        } else {
          _loadingMore = true;
        }
      });
    }

    try {
      final page = await _repository.fetchPage(
        offset: offset,
        channel: _selectedFeedChannel,
      );
      if (!mounted || token != _requestToken) return;

      setState(() {
        if (reset) _posts = [];
        _posts = [..._posts, ...page];
        _hasMore = page.length == 10;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || token != _requestToken) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _selectChannel(int index) async {
    if (index == 5) {
      context.go('/shop');
      return;
    }

    if (index == 2 && !AuthService.instance.isSignedIn) {
      final signedIn = await requireSignIn(
        context,
        reason: 'view_following_feed',
      );
      if (!signedIn || !mounted) return;
    }

    if (_channel == index) {
      if (index == 0) {
        setState(() => _showCategories = !_showCategories);
      }
      return;
    }

    setState(() {
      _channel = index;
      _showCategories = false;
      _posts = [];
      _hasMore = true;
      _error = null;
      _loading = true;
      _loadingMore = false;
    });
    _requestToken++;
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    await _loadPage(reset: true);
  }

  Future<void> _openFollowing() async {
    final signedIn = await requireSignIn(
      context,
      reason: 'view_following_feed',
    );
    if (signedIn && mounted) {
      await _loadPage(reset: true);
    }
  }

  void _showComingSoon(String label) {
    final s = AppStrings.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.isZh ? '$label功能正在建设中' : '$label is coming soon.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final channels = [
      s.all,
      s.recommended,
      s.following,
      s.live,
      s.nearby,
      s.marketplace,
    ];

    final categories = s.isZh
        ? [
            '学习',
            '音乐',
            '电影',
            '综艺',
            '短剧',
            '游戏',
            '图文',
            '短视频',
            '长视频',
            '美食',
            '旅行',
            '科技',
            '运动',
            '摄影',
          ]
        : [
            'Learning',
            'Music',
            'Movies',
            'Shows',
            'Drama',
            'Gaming',
            'Photos',
            'Shorts',
            'Video',
            'Food',
            'Travel',
            'Tech',
            'Sports',
            'Photography',
          ];

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 58,
        titleSpacing: 12,
        title: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: List.generate(channels.length, (index) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: InkWell(
                        onTap: () => _selectChannel(index),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              channels[index],
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: _channel == index
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Container(
                              height: 2,
                              width: 18,
                              color: _channel == index
                                  ? Theme.of(context).colorScheme.onSurface
                                  : Colors.transparent,
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
            IconButton(
              tooltip: s.isZh ? '投屏' : 'Cast',
              onPressed: () => _showComingSoon(s.isZh ? '投屏' : 'Casting'),
              icon: const Icon(Icons.cast, size: 20),
            ),
            IconButton(
              tooltip: s.isZh ? '搜索' : 'Search',
              onPressed: () => _showComingSoon(s.isZh ? '搜索' : 'Search'),
              icon: const Icon(Icons.search, size: 21),
            ),
            IconButton(
              tooltip: s.isZh ? '扫码' : 'Scan',
              onPressed: () => _showComingSoon(s.isZh ? '扫码' : 'Scanner'),
              icon: const Icon(Icons.qr_code_scanner, size: 20),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_showCategories)
            SizedBox(
              height: 42,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: categories.length + 1,
                separatorBuilder: (_, __) => const SizedBox(width: 16),
                itemBuilder: (_, index) => Center(
                  child: Text(
                    index == categories.length
                        ? (s.isZh ? '更多' : 'More')
                        : categories[index],
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ),
            ),
          Expanded(child: _buildChannelBody(s)),
        ],
      ),
    );
  }

  Widget _buildChannelBody(AppStrings s) {
    if (_channel == 1) {
      return _InfoState(
        icon: Icons.auto_awesome_outlined,
        title: s.isZh ? '个性化推荐正在完善' : 'Personalized recommendations are in progress',
        message: s.isZh
            ? '当前“全部”频道展示最新公开内容。推荐频道将在观看偏好、互动信号和内容质量排序接入后开放。'
            : 'The All feed currently shows recent public posts. Recommendations will be enabled after watch preferences, engagement signals and content-quality ranking are connected.',
      );
    }

    if (_channel == 5) {
      return _InfoState(
        icon: Icons.storefront_outlined,
        title: s.isZh ? 'LikeDo 商城' : 'LikeDo Shop',
        message: s.isZh
            ? '商品目录、店铺、购物车和结算模块正在接入。'
            : 'Catalog, stores, cart and checkout are being connected.',
      );
    }

    if (_channel == 4) {
      return _InfoState(
        icon: Icons.location_on_outlined,
        title: s.isZh ? '附近内容' : 'Nearby',
        message: s.isZh
            ? '附近内容将在位置授权和距离排序接入后显示。'
            : 'Nearby posts will appear after location permission and distance ranking are implemented.',
      );
    }

    if (_channel == 2 && !AuthService.instance.isSignedIn) {
      return _InfoState(
        icon: Icons.people_outline,
        title: s.isZh ? '关注动态' : 'Following feed',
        message: s.isZh
            ? '登录后查看你关注的创作者。你仍然可以继续浏览公开内容。'
            : 'Sign in to see creators you follow. Public content remains available without an account.',
        actionLabel: s.login,
        onAction: _openFollowing,
      );
    }

    if (_loading && _posts.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && _posts.isEmpty) {
      return _InfoState(
        icon: Icons.cloud_off_outlined,
        title: s.isZh ? '内容暂时无法加载' : 'Could not load the feed',
        message: s.isZh
            ? '请检查网络连接后重试。'
            : 'Check your connection and try again.',
        actionLabel: s.isZh ? '重试' : 'Retry',
        onAction: () => _loadPage(reset: true),
      );
    }

    if (_posts.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _loadPage(reset: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 110),
            Icon(
              Icons.dynamic_feed_outlined,
              size: 48,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 14),
            Center(
              child: Text(
                AppConfig.supabaseConfigured
                    ? (s.isZh ? '还没有公开内容' : 'No public posts yet')
                    : (s.isZh ? '内容服务尚未配置' : 'Feed service is not configured'),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                s.isZh
                    ? '下拉刷新，看看有没有新内容。'
                    : 'Pull down to check for new posts.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _loadPage(reset: true),
      child: ListView.builder(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
        itemCount: _posts.length + (_loadingMore || _error != null ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= _posts.length) {
            if (_error != null) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: TextButton(
                    onPressed: _loadPage,
                    child: Text(s.isZh ? '加载失败，点击重试' : 'Load failed. Tap to retry'),
                  ),
                ),
              );
            }
            return const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return _FeedPostCard(post: _posts[index]);
        },
      ),
    );
  }
}

class _FeedPostCard extends StatelessWidget {
  const _FeedPostCard({required this.post});

  final FeedPost post;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasMedia = post.mediaUrl != null && post.mediaUrl!.isNotEmpty;
    final isTextOnly = post.contentType == 'text';
    final isVideo = post.contentType == 'video' ||
        post.contentType == 'short_video';

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundImage: post.avatarUrl == null
                      ? null
                      : NetworkImage(post.avatarUrl!),
                  child: post.avatarUrl == null
                      ? const Icon(Icons.person_outline, size: 19)
                      : null,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '@${post.username}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Text(
                  _formatDate(post.createdAt),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            if (post.title.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                post.title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (post.description?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 6),
              Text(post.description!),
            ],
            if (hasMedia) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: (isTextOnly || post.contentType == 'image_text')
                      ? 4 / 3
                      : 16 / 9,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: Image.network(
                          post.mediaUrl!,
                          fit: BoxFit.cover,
                          loadingBuilder: (context, child, progress) {
                            if (progress == null) return child;
                            return const ColoredBox(
                              color: Color(0x11000000),
                              child: Center(child: CircularProgressIndicator()),
                            );
                          },
                          errorBuilder: (_, __, ___) => const ColoredBox(
                            color: Color(0x11000000),
                            child: Center(
                              child: Icon(Icons.broken_image_outlined, size: 38),
                            ),
                          ),
                        ),
                      ),
                      if (isVideo)
                        DecoratedBox(
                          decoration: const BoxDecoration(
                            color: Color(0x66000000),
                            shape: BoxShape.circle,
                          ),
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 38,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ] else if (isVideo) ...[
              const SizedBox(height: 12),
              AspectRatio(
                aspectRatio: 16 / 9,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Center(
                    child: Icon(Icons.play_circle_outline, size: 44),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.favorite_border,
                  size: 17,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 5),
                Text('${post.likeCount}'),
                const SizedBox(width: 18),
                Icon(
                  Icons.mode_comment_outlined,
                  size: 17,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 5),
                Text('${post.commentCount}'),
                const Spacer(),
                Text(
                  _contentTypeLabel(post.contentType),
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    final now = DateTime.now();
    final difference = now.difference(local);
    if (difference.inMinutes < 1) return 'now';
    if (difference.inHours < 1) return '${difference.inMinutes}m';
    if (difference.inDays < 1) return '${difference.inHours}h';
    if (difference.inDays < 7) return '${difference.inDays}d';
    return '${local.month}/${local.day}';
  }

  String _contentTypeLabel(String type) {
    switch (type) {
      case 'short_video':
        return 'Shorts';
      case 'image_text':
        return '图文';
      case 'live':
        return 'LIVE';
      case 'collection':
        return '合集';
      case 'product':
        return '商品';
      case 'video':
        return 'Video';
      default:
        return 'Post';
    }
  }
}

class _InfoState extends StatelessWidget {
  const _InfoState({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 14),
            Text(
              title,
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
