import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/auth/auth_session_aware_state.dart';
import '../../../core/config/app_config.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../app/tab_refresh_controller.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/feed_post.dart';
import '../data/feed_repository.dart';
import '../../../shared/models/content_category.dart';
import '../../shorts/data/shorts_comment.dart';
import '../../nearby/presentation/nearby_screen.dart';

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
  String? _selectedCategory;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  int _requestToken = 0;
  List<FeedPost> _posts = [];
  String? _activeUserId;

  @override
  void initState() {
    super.initState();
    _activeUserId = AuthService.instance.currentUser?.id;
    _scrollController.addListener(_handleScroll);
    TabRefreshController.listenable(0).addListener(_handleTabReselected);
    AuthService.instance.addListener(_handleAuthStateChanged);
    _loadPage(reset: true);
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_handleAuthStateChanged);
    TabRefreshController.listenable(0).removeListener(_handleTabReselected);
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    super.dispose();
  }

  void _handleTabReselected() {
    if (!mounted) return;
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    _loadPage(reset: true);
  }

  void _handleAuthStateChanged() {
    if (!mounted) return;
    final currentUserId = AuthService.instance.currentUser?.id;
    if (currentUserId == _activeUserId) return;

    _activeUserId = currentUserId;
    if (_channel != 2) return;

    // Never carry one account's following feed into another account session.
    _requestToken++;
    setState(() {
      _posts = [];
      _loading = true;
      _loadingMore = false;
      _hasMore = true;
      _error = null;
    });
    // The Following destination remains browsable in guest mode. The
    // repository serves public posts to guests and followed creators' posts
    // to authenticated accounts.
    _loadPage(reset: true);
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
      case 4:
        return FeedChannel.audio;
      default:
        return _channel == 1 ? FeedChannel.recommended : FeedChannel.all;
    }
  }

  Future<void> _loadPage({bool reset = false}) async {
    if (_channel == 4 || _channel == 6) {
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
      final page = _channel == 5
          ? await _repository.fetchDynamicPage(offset: offset)
          : await _repository.fetchPage(
              offset: offset,
              channel: _selectedFeedChannel,
              category: _channel == 0 ? _selectedCategory : null,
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
    if (index == 6) {
      context.push('/shop');
      return;
    }

    // Guests can open Following and see its sign-in prompt. Only
    // account-specific actions require authentication.
    if (index == 0 && _channel != 0) {
      // The first tap on All both selects the feed and opens its category row.
      setState(() {
        _channel = 0;
        _selectedCategory = null;
        _showCategories = true;
        _posts = [];
        _hasMore = true;
        _error = null;
        _loading = true;
        _loadingMore = false;
      });
      _requestToken++;
      if (_scrollController.hasClients) _scrollController.jumpTo(0);
      await _loadPage(reset: true);
      return;
    }

    if (_channel == index) {
      if (index == 0) {
        setState(() => _showCategories = !_showCategories);
      }
      return;
    }

    setState(() {
      _channel = index;
      _selectedCategory = null;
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

  Future<void> _selectCategory(String? category) async {
    if (_selectedCategory == category && category != null) return;
    setState(() {
      _selectedCategory = category;
      _posts = [];
      _hasMore = true;
      _error = null;
      _loading = true;
      _loadingMore = false;
    });
    _requestToken++;
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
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
      s.dynamic,
      s.marketplace,
    ];

    final categories = ContentCategory.values;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 50,
        titleSpacing: 8,
        title: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(channels.length, (index) {
                    final selected = _channel == index;
                    return Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => _selectChannel(index),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                channels[index],
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  fontSize: 14,
                                  height: 1.1,
                                  letterSpacing: 0,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  color: selected
                                      ? Theme.of(context).colorScheme.onSurface
                                      : Theme.of(context).colorScheme.onSurfaceVariant,
                                ),
                              ),

                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
            const SizedBox(width: 2),
            _HomeHeaderAction(
              tooltip: s.isZh ? '投屏' : 'Cast',
              icon: Icons.cast,
              onPressed: () => _showComingSoon(s.isZh ? '投屏' : 'Casting'),
            ),
            _HomeHeaderAction(
              tooltip: s.isZh ? '搜索' : 'Search',
              icon: Icons.search,
              onPressed: () => context.push('/search'),
            ),
            _HomeHeaderAction(
              tooltip: s.isZh ? '扫码' : 'Scan',
              icon: Icons.qr_code_scanner,
              onPressed: () => _showComingSoon(s.isZh ? '扫码' : 'Scanner'),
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
                itemBuilder: (_, index) {
                  final category = index == 0 ? null : categories[index - 1];
                  final selected = _selectedCategory == category?.key;
                  final label = category?.label(s.isZh) ??
                      (s.isZh ? '全部' : 'All');
                  return Center(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _selectCategory(category?.key),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3,
                          vertical: 7,
                        ),
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w400,
                            color: selected
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          Expanded(child: _buildChannelBody(s)),
        ],
      ),
    );
  }

  // Keep chronological order while rendering adjacent Shorts in pairs.
  List<Object> _buildFeedEntries() {
    final entries = <Object>[];
    var shortRow = <FeedPost>[];

    void flushShortRow() {
      if (shortRow.isNotEmpty) {
        entries.add(List<FeedPost>.unmodifiable(shortRow));
        shortRow = <FeedPost>[];
      }
    }

    for (final post in _posts) {
      if (post.contentType == 'short_video') {
        shortRow.add(post);
        if (shortRow.length == 2) flushShortRow();
      } else {
        flushShortRow();
        entries.add(post);
      }
    }
    flushShortRow();
    return entries;
  }

  Widget _buildChannelBody(AppStrings s) {
    if (_channel == 6) {
      return _InfoState(
        icon: Icons.storefront_outlined,
        title: s.isZh ? 'LikeDo 商城' : 'LikeDo Shop',
        message: s.isZh
            ? '商品目录、店铺、购物车和结算模块正在接入。'
            : 'Catalog, stores, cart and checkout are being connected.',
      );
    }

    if (_channel == 4) {
      return const NearbyScreen();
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
        message: _selectedCategory != null &&
                _error!.contains('CONTENT_CATEGORY_SCHEMA_NOT_DEPLOYED')
            ? (s.isZh
                ? '内容分类正在等待服务器升级，暂时可以继续浏览全部内容。'
                : 'Category filtering is waiting for a server upgrade. You can still browse all posts.')
            : (s.isZh
                ? '请检查网络连接后重试。'
                : 'Check your connection and try again.'),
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
                    ? (_selectedCategory != null
                        ? (s.isZh ? '该分类暂无内容' : 'No posts in this category yet')
                        : (s.isZh ? '还没有公开内容' : 'No public posts yet'))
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

    final entries = _buildFeedEntries();
    return RefreshIndicator(
      onRefresh: () => _loadPage(reset: true),
      child: ListView.builder(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 20),
        itemCount: entries.length + (_loadingMore || _error != null ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= entries.length) {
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

          final entry = entries[index];
          if (entry is List<FeedPost>) {
            return _ShortsShelf(
              posts: entry,
              title: s.isZh ? '短视频' : 'Shorts',
              onPostTap: (post) => context.push('/posts/${post.id}'),
            );
          }

          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: _InteractiveFeedPostCard(
              post: entry as FeedPost,
              repository: _repository,
            ),
          );
        },
      ),
    );
  }
}

class _ShortsShelf extends StatelessWidget {
  const _ShortsShelf({
    required this.posts,
    required this.title,
    required this.onPostTap,
  });

  final List<FeedPost> posts;
  final String title;
  final ValueChanged<FeedPost> onPostTap;

  @override
  Widget build(BuildContext context) {
    if (posts.isEmpty) return const SizedBox.shrink();
    final rows = <List<FeedPost>>[];
    for (var index = 0; index < posts.length; index += 2) {
      rows.add(posts.skip(index).take(2).toList(growable: false));
    }

    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Row(
              children: [
                const Icon(Icons.play_arrow_rounded, size: 19),
                const SizedBox(width: 5),
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
          ),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var index = 0; index < row.length; index++) ...[
                    if (index > 0) const SizedBox(width: 8),
                    Expanded(
                      child: _ShortsGridCard(
                        post: row[index],
                        onTap: () => onPostTap(row[index]),
                      ),
                    ),
                  ],
                  if (row.length == 1) const Expanded(child: SizedBox()),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ShortsGridCard extends StatelessWidget {
  const _ShortsGridCard({
    required this.post,
    required this.onTap,
  });

  final FeedPost post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // A video URL is not an image. Only render a real thumbnail here;
    // otherwise show a stable placeholder instead of a broken-image tile.
    final imageUrl = post.thumbnailUrl;
    final theme = Theme.of(context);
    final s = AppStrings.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 9 / 16,
              child: imageUrl == null || imageUrl.isEmpty
                  ? ColoredBox(
                      color: theme.colorScheme.surfaceContainerHighest,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.play_circle_outline_rounded,
                              size: 36,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              s.isZh ? '视频预览' : 'Video preview',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : Image.network(
                      imageUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => ColoredBox(
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: const Center(
                          child: Icon(Icons.broken_image_outlined),
                        ),
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(9, 8, 9, 9),
              child: Text(
                post.title.trim().isEmpty ? post.authorName : post.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeHeaderAction extends StatelessWidget {
  const _HomeHeaderAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 40,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 32, height: 40),
        visualDensity: VisualDensity.compact,
        icon: Icon(icon, size: 19),
      ),
    );
  }
}

class _FeedPostCard extends StatelessWidget {
  const _FeedPostCard({required this.post, required this.onTap, this.trailingAction});

  final FeedPost post;
  final VoidCallback onTap;
  final Widget? trailingAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isTextOnly = post.contentType == 'text';
    final isVideo = post.contentType == 'video' ||
        post.contentType == 'short_video';
    final isAudio = post.contentType == 'audio';
    final isLive = post.contentType == 'live';
    final previewUrl = isAudio ? null : (isVideo ? post.thumbnailUrl : post.mediaUrl);
    final hasMedia = previewUrl != null && previewUrl.isNotEmpty;

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 14),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => context.push('/users/${post.authorId}'),
                    borderRadius: BorderRadius.circular(24),
                    child: Row(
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
                      ],
                    ),
                  ),
                ),
                if (trailingAction != null) ...[
                  trailingAction!,
                  const SizedBox(width: 8),
                ],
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
            if (isAudio) ...[
              const SizedBox(height: 12),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(Icons.headphones_rounded,
                          size: 34, color: theme.colorScheme.onSurfaceVariant),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(AppStrings.of(context).isZh ? '音频作品' : 'Audio track',
                                style: theme.textTheme.titleSmall),
                            Text(AppStrings.of(context).isZh ? '点击打开播放器' : 'Tap to open the player',
                                style: theme.textTheme.bodySmall),
                          ],
                        ),
                      ),
                      const Icon(Icons.play_circle_outline, size: 30),
                    ],
                  ),
                ),
              ),
            ],
            if (post.contentType == 'collection') ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => context.push('/collections/${post.id}'),
                  icon: const Icon(Icons.collections_bookmark_outlined),
                  label: Text(AppStrings.of(context).isZh ? '打开合集' : 'Open collection'),
                ),
              ),
            ],
            if (hasMedia) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: (isTextOnly || post.contentType == 'image_text')
                      ? 4 / 3
                      : 16 / 9,
                  child: post.contentType == 'image_text' &&
                          post.mediaUrls.length > 1
                      ? _ImageTextMediaCarousel(urls: post.mediaUrls)
                      : Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned.fill(
                              child: Image.network(
                                previewUrl,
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
                            if (isLive)
                              Positioned(
                                left: 10,
                                top: 10,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Colors.red.shade700,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      AppStrings.of(context).isZh ? '直播' : 'LIVE',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
              ),
            ] else if (isVideo || isLive) ...[
              const SizedBox(height: 12),
              AspectRatio(
                aspectRatio: 16 / 9,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: isLive
                        ? DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.red.shade700,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              child: Text(
                                AppStrings.of(context).isZh ? '直播' : 'LIVE',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          )
                        : const Icon(Icons.play_circle_outline, size: 44),
                  ),
                ),
              ),
            ],

          ],
          ),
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

}


class _ImageTextMediaCarousel extends StatefulWidget {
  const _ImageTextMediaCarousel({required this.urls});

  final List<String> urls;

  @override
  State<_ImageTextMediaCarousel> createState() => _ImageTextMediaCarouselState();
}

class _ImageTextMediaCarouselState extends State<_ImageTextMediaCarousel> {
  final _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        PageView.builder(
          controller: _controller,
          itemCount: widget.urls.length,
          onPageChanged: (index) => setState(() => _index = index),
          itemBuilder: (context, index) => Image.network(
            widget.urls[index],
            fit: BoxFit.cover,
            width: double.infinity,
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;
              return const ColoredBox(
                color: Color(0x11000000),
                child: Center(child: CircularProgressIndicator()),
              );
            },
            errorBuilder: (_, __, ___) => const ColoredBox(
              color: Color(0x11000000),
              child: Center(child: Icon(Icons.broken_image_outlined, size: 38)),
            ),
          ),
        ),
        Positioned(
          right: 10,
          top: 10,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0x99000000),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              child: Text(
                '${_index + 1}/${widget.urls.length}',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 9,
          left: 0,
          right: 0,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              widget.urls.length,
              (index) => AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: index == _index ? 14 : 5,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(index == _index ? 0.95 : 0.55),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _InteractiveFeedPostCard extends StatefulWidget {
  const _InteractiveFeedPostCard({required this.post, required this.repository});
  final FeedPost post;
  final FeedRepository repository;
  @override
  State<_InteractiveFeedPostCard> createState() => _InteractiveFeedPostCardState();
}

class _InteractiveFeedPostCardState
    extends State<_InteractiveFeedPostCard>
    with AuthSessionAwareState<_InteractiveFeedPostCard> {
  bool _liked = false;
  bool _bookmarked = false;
  bool _following = false;
  bool _busy = false;
  int _requestToken = 0;
  late int _likeCount;
  late int _commentCount;

  @override
  void initState() {
    super.initState();
    _likeCount = widget.post.likeCount;
    _commentCount = widget.post.commentCount;
    _loadEngagement();
  }

  @override
  void didUpdateWidget(covariant _InteractiveFeedPostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.id != widget.post.id) {
      _requestToken++;
      _liked = false;
      _bookmarked = false;
      _following = false;
      _busy = false;
      _likeCount = widget.post.likeCount;
      _commentCount = widget.post.commentCount;
      _loadEngagement();
    }
  }

  @override
  void onAuthSessionChanged(AuthSessionChange change) {
    _requestToken++;
    if (!mounted) return;
    setState(() {
      _liked = false;
      _bookmarked = false;
      _following = false;
      _busy = false;
    });
    if (change.currentUserId != null) _loadEngagement();
  }

  Future<void> _loadEngagement() async {
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    final requestToken = _requestToken;
    if (userId == null || !AppConfig.supabaseConfigured) return;
    try {
      final results = await Future.wait([
        widget.repository.hasLiked(widget.post.id, expectedUserId: userId),
        widget.repository.hasBookmarked(widget.post.id, expectedUserId: userId),
        widget.repository.hasFollowed(widget.post.authorId, expectedUserId: userId),
      ]);
      if (!mounted ||
          requestToken != _requestToken ||
          !isCurrentAuthSession(session)) return;
      setState(() {
        _liked = results[0];
        _bookmarked = results[1];
        _following = results[2];
      });
    } catch (_) {
      // Engagement state must not prevent public feed browsing.
    }
  }

  Future<bool> _ensureSignedIn(String reason) async {
    if (AuthService.instance.isSignedIn) return true;
    return requireSignIn(context, reason: reason);
  }

  void _showActionError() {
    if (!mounted) return;
    final isZh = AppStrings.of(context).isZh;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(isZh ? '操作失败，请稍后重试。' : 'Could not complete the action. Try again.')),
    );
  }

  Future<void> _toggleLike() async {
    if (_busy || !await _ensureSignedIn('like')) return;
    final session = AuthService.instance.sessionSnapshot;
    if (session.userId == null) return;
    final requestToken = _requestToken;
    setState(() => _busy = true);
    try {
      final liked = await widget.repository.toggleLike(widget.post.id, expectedUserId: session.userId!);
      if (!mounted ||
          requestToken != _requestToken ||
          !isCurrentAuthSession(session)) return;
      final counts = await widget.repository.fetchPostCounts(widget.post.id);
      if (!mounted ||
          requestToken != _requestToken ||
          !isCurrentAuthSession(session)) return;
      setState(() {
        _liked = liked;
        _likeCount = counts?.likeCount ??
            (_likeCount + (liked ? 1 : -1)).clamp(0, 1 << 31).toInt();
        if (counts != null) _commentCount = counts.commentCount;
      });
    } catch (_) {
      if (mounted && requestToken == _requestToken && isCurrentAuthSession(session)) {
        _showActionError();
      }
    } finally {
      if (mounted && requestToken == _requestToken && isCurrentAuthSession(session)) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _toggleFollow() async {
    if (_busy || widget.post.authorId == AuthService.instance.currentUser?.id) {
      return;
    }
    if (!await _ensureSignedIn('follow')) return;
    final session = AuthService.instance.sessionSnapshot;
    if (session.userId == null) return;
    final requestToken = _requestToken;
    setState(() => _busy = true);
    try {
      final following = await widget.repository.toggleFollow(widget.post.authorId, expectedUserId: session.userId!);
      if (!mounted ||
          requestToken != _requestToken ||
          !isCurrentAuthSession(session)) return;
      setState(() => _following = following);
    } catch (_) {
      if (mounted && requestToken == _requestToken && isCurrentAuthSession(session)) {
        _showActionError();
      }
    } finally {
      if (mounted && requestToken == _requestToken && isCurrentAuthSession(session)) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _toggleBookmark() async {
    if (_busy || !await _ensureSignedIn('bookmark')) return;
    final session = AuthService.instance.sessionSnapshot;
    if (session.userId == null) return;
    final requestToken = _requestToken;
    setState(() => _busy = true);
    try {
      final saved = await widget.repository.toggleBookmark(widget.post.id, expectedUserId: session.userId!);
      if (!mounted ||
          requestToken != _requestToken ||
          !isCurrentAuthSession(session)) return;
      setState(() => _bookmarked = saved);
    } catch (_) {
      if (mounted && requestToken == _requestToken && isCurrentAuthSession(session)) {
        _showActionError();
      }
    } finally {
      if (mounted && requestToken == _requestToken && isCurrentAuthSession(session)) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _refreshCounts() async {
    final session = AuthService.instance.sessionSnapshot;
    final counts = await widget.repository.fetchPostCounts(widget.post.id);
    if (!mounted || !AuthService.instance.isCurrentIdentity(session) || counts == null) return;
    setState(() {
      _likeCount = counts.likeCount;
      _commentCount = counts.commentCount;
    });
  }

  Future<void> _openPost() async {
    if (widget.post.contentType == 'collection') {
      await context.push('/collections/${widget.post.id}');
      return;
    }
    await context.push('/posts/${widget.post.id}');
    await _refreshCounts();
  }

  Future<void> _openComments() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => _HomeCommentsSheet(postId: widget.post.id, repository: widget.repository),
    );
    if (created == true && mounted) await _refreshCounts();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FeedPostCard(
          post: widget.post,
          onTap: _openPost,
          trailingAction: widget.post.authorId == AuthService.instance.currentUser?.id
              ? null
              : TextButton(
                  onPressed: _busy ? null : _toggleFollow,
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.onSurface,
                    visualDensity: VisualDensity.compact,
                    minimumSize: const Size(48, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Text(
                    _following
                        ? (s.isZh ? '已关注' : 'Following')
                        : (s.isZh ? '关注' : 'Follow'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          child: Row(
            children: [
              _FeedEngagementButton(
                icon: _liked ? Icons.favorite : Icons.favorite_border,
                label: '$_likeCount',
                color: _liked ? Colors.redAccent : theme.colorScheme.onSurfaceVariant,
                onPressed: _busy ? null : _toggleLike,
              ),
              const SizedBox(width: 22),
              _FeedEngagementButton(
                icon: Icons.mode_comment_outlined,
                label: '$_commentCount',
                onPressed: _openComments,
              ),
              const Spacer(),
              IconButton(
                tooltip: s.isZh ? '收藏' : 'Save',
                visualDensity: VisualDensity.compact,
                onPressed: _busy ? null : _toggleBookmark,
                icon: Icon(
                  _bookmarked ? Icons.bookmark : Icons.bookmark_border,
                  color: _bookmarked ? Colors.amber.shade700 : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(s.isZh ? '收藏' : 'Save', style: theme.textTheme.labelSmall),
            ],
          ),
        ),
      ],
    );
  }
}

class _FeedEngagementButton extends StatelessWidget {
  const _FeedEngagementButton({required this.icon, required this.label, required this.onPressed, this.color});
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 19, color: color ?? theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 6),
            Text(label, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _HomeCommentsSheet extends StatefulWidget {
  const _HomeCommentsSheet({required this.postId, required this.repository});
  final String postId;
  final FeedRepository repository;
  @override
  State<_HomeCommentsSheet> createState() => _HomeCommentsSheetState();
}

class _HomeCommentsSheetState extends State<_HomeCommentsSheet>
    with AuthSessionAwareState<_HomeCommentsSheet> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  List<ShortsComment> _comments = [];
  bool _loading = true;
  bool _sending = false;
  String? _error;
  int _requestToken = 0;

  @override
  void initState() {
    super.initState();
    _loadComments();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  void onAuthSessionChanged(AuthSessionChange change) {
    _requestToken++;
    if (!mounted) return;
    _controller.clear();
    setState(() {
      _sending = false;
      _loading = true;
      _error = null;
    });
    _loadComments();
  }

  Future<void> _loadComments() async {
    final requestToken = _requestToken;
    try {
      final comments = await widget.repository.fetchShortsComments(widget.postId);
      if (!mounted || requestToken != _requestToken) return;
      setState(() {
        _comments = comments;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || requestToken != _requestToken) return;
      setState(() {
        _loading = false;
        _error = AppStrings.of(context).isZh ? '评论暂时无法加载。' : 'Comments could not be loaded.';
      });
    }
  }

  Future<void> _sendComment() async {
    if (_sending) return;
    if (!AuthService.instance.isSignedIn) {
      final allowed = await requireSignIn(context, reason: 'comment');
      if (!allowed || !mounted) return;
    }
    final text = _controller.text.trim();
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (text.isEmpty || userId == null) return;
    final requestToken = _requestToken;
    setState(() => _sending = true);
    try {
      await widget.repository.addShortsComment(
        widget.postId,
        text,
        expectedUserId: userId,
      );
      if (!mounted ||
          requestToken != _requestToken ||
          !isCurrentAuthSession(session)) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted ||
          requestToken != _requestToken ||
          !isCurrentAuthSession(session)) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.of(context).isZh ? '评论发送失败，请稍后重试。' : 'Comment could not be sent. Try again.')),
      );
    } finally {
      if (mounted && requestToken == _requestToken) {
        setState(() => _sending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = AppStrings.of(context).isZh;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.72,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
                child: Row(
                  children: [
                    Expanded(child: Text(isZh ? '评论' : 'Comments', style: Theme.of(context).textTheme.titleMedium)),
                    IconButton(onPressed: () => Navigator.of(context).pop(false), icon: const Icon(Icons.close)),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(child: Text(_error!))
                        : _comments.isEmpty
                            ? Center(child: Text(isZh ? '还没有评论，来发表第一条吧。' : 'No comments yet. Start the conversation.'))
                            : ListView.separated(
                                padding: const EdgeInsets.all(16),
                                itemCount: _comments.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 16),
                                itemBuilder: (context, index) {
                                  final comment = _comments[index];
                                  return Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      CircleAvatar(
                                        radius: 18,
                                        backgroundImage: comment.avatarUrl == null ? null : NetworkImage(comment.avatarUrl!),
                                        child: comment.avatarUrl == null ? const Icon(Icons.person_outline, size: 18) : null,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(comment.displayName.isEmpty ? '@${comment.username}' : comment.displayName, style: Theme.of(context).textTheme.labelMedium),
                                            const SizedBox(height: 4),
                                            Text(comment.content),
                                          ],
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 3000,
                        decoration: InputDecoration(
                          hintText: isZh ? '说点什么...' : 'Write a comment...',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(22)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          counterText: '',
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _sending ? null : _sendComment,
                      icon: _sending ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_rounded),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
