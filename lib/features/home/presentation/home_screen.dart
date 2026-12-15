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
        title: s.isZh ? '登录后查看关注内容' : 'Sign in to view Following',
        message: s.isZh ? '登录后查看你关注的创作者。' : 'Sign in to see creators you follow.',
      );
    }

    if (_channel == 3) {
      return _InfoState(
        icon: Icons.wifi_tethering,
        title: s.isZh ? '直播内容' : 'Live',
        message: s.isZh ? '当前没有正在直播的内容。' : 'There are no live streams right now.',
      );
    }

    return _buildFeed(s);
  }

  Widget _buildFeed(AppStrings s) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return _ErrorState(message: _error!, onRetry: () => _loadPage(reset: true));
    }
    if (_posts.isEmpty) {
      return _InfoState(
        icon: Icons.dynamic_feed_outlined,
        title: s.isZh ? '还没有公开内容' : 'No public posts yet',
        message: s.isZh ? '发布第一条内容，让 LikeDo 热闹起来。' : 'Publish the first post to get things started.',
      );
    }
    return RefreshIndicator(
        onRefresh: () => _loadPage(reset: true),
        child: ListView.builder(
          controller: _scrollController,
          itemCount: _posts.length + (_loadingMore ? 1 : 0),
          itemBuilder: (context, index) {
            if (index >= _posts.length) {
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

  // Remaining feed card and state widgets follow.
}
