import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../core/config/app_config.dart';
import '../../../core/l10n/app_strings.dart';
import '../../home/data/feed_post.dart';
import '../../home/data/feed_repository.dart';

class ShortsScreen extends StatefulWidget {
  const ShortsScreen({super.key});

  @override
  State<ShortsScreen> createState() => _ShortsScreenState();
}

class _ShortsScreenState extends State<ShortsScreen> {
  final _repository = FeedRepository();
  final _pageController = PageController();
  final List<FeedPost> _posts = [];

  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _currentIndex = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPage();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _loadPage() async {
    if (_loadingMore || !_hasMore) return;

    setState(() {
      if (_posts.isEmpty) {
        _loading = true;
      } else {
        _loadingMore = true;
      }
      _error = null;
    });

    try {
      final page = await _repository.fetchShortsPage(offset: _posts.length);
      if (!mounted) return;
      setState(() {
        _posts.addAll(page);
        _hasMore = page.length == 10;
        _loading = false;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = AppStrings.of(context).isZh
            ? '短视频暂时无法加载，请检查网络后重试。'
            : 'Short videos could not be loaded. Check your connection and retry.';
      });
    }
  }

  void _onPageChanged(int index) {
    setState(() => _currentIndex = index);
    if (index >= _posts.length - 2) {
      _loadPage();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isZh = AppStrings.of(context).isZh;

    if (!AppConfig.supabaseConfigured) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: _ShortsMessage(
          message: isZh ? '短视频服务尚未配置' : 'Short-video service is not configured',
        ),
      );
    }

    if (_loading && _posts.isEmpty) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }

    if (_error != null && _posts.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: _ShortsMessage(
          message: _error!,
          actionLabel: isZh ? '重试' : 'Retry',
          onAction: _loadPage,
        ),
      );
    }

    if (_posts.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: _ShortsMessage(
          message: isZh ? '暂时还没有公开短视频' : 'No public short videos yet',
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: PageView.builder(
        controller: _pageController,
        scrollDirection: Axis.vertical,
        itemCount: _posts.length,
        onPageChanged: _onPageChanged,
        itemBuilder: (context, index) => _ShortVideoPage(
          key: ValueKey(_posts[index].id),
          post: _posts[index],
          isActive: index == _currentIndex,
        ),
      ),
    );
  }
}

class _ShortVideoPage extends StatefulWidget {
  const _ShortVideoPage({
    super.key,
    required this.post,
    required this.isActive,
  });

  final FeedPost post;
  final bool isActive;

  @override
  State<_ShortVideoPage> createState() => _ShortVideoPageState();
}

class _ShortVideoPageState extends State<_ShortVideoPage> {
  VideoPlayerController? _controller;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _initializePlayer();
  }

  @override
  void didUpdateWidget(covariant _ShortVideoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) {
      _syncPlayback();
    }
  }

  Future<void> _syncPlayback() async {
    final controller = _controller;
    if (!_ready || controller == null) return;

    if (widget.isActive) {
      if (!controller.value.isPlaying) await controller.play();
    } else if (controller.value.isPlaying) {
      await controller.pause();
    }
  }

  Future<void> _initializePlayer() async {
    final url = widget.post.mediaUrl;
    if (url == null || url.isEmpty) return;

    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    _controller = controller;

    try {
      await controller.initialize();
      await controller.setLooping(true);
      if (!mounted) return;
      setState(() => _ready = true);
      if (widget.isActive) {
        await controller.play();
      } else {
        await controller.pause();
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _togglePlayback() {
    final controller = _controller;
    if (!_ready || controller == null) return;

    if (controller.value.isPlaying) {
      controller.pause();
    } else {
      controller.play();
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final post = widget.post;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _togglePlayback,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_ready && controller != null)
            ColoredBox(
              color: Colors.black,
              child: Center(
                child: AspectRatio(
                  aspectRatio: controller.value.aspectRatio,
                  child: VideoPlayer(controller),
                ),
              ),
            )
          else
            ColoredBox(
              color: Colors.black,
              child: Center(
                child: _failed
                    ? const Icon(Icons.error_outline, color: Colors.white70, size: 52)
                    : const CircularProgressIndicator(color: Colors.white70),
              ),
            ),
          if (_ready && controller != null && !controller.value.isPlaying)
            const Center(
              child: Icon(Icons.play_circle_outline, color: Colors.white70, size: 76),
            ),
          Positioned(
            left: 16,
            right: 86,
            bottom: 28,
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '@${post.username}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (post.title.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      post.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 15),
                    ),
                  ],
                  if (post.description?.isNotEmpty == true) ...[
                    const SizedBox(height: 5),
                    Text(
                      post.description!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Positioned(
            right: 14,
            bottom: 42,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircleAvatar(
                    radius: 23,
                    backgroundColor: Colors.white24,
                    child: Icon(Icons.person_outline, color: Colors.white),
                  ),
                  const SizedBox(height: 22),
                  _ShortsMetric(icon: Icons.favorite_border, count: post.likeCount),
                  const SizedBox(height: 20),
                  _ShortsMetric(icon: Icons.mode_comment_outlined, count: post.commentCount),
                  const SizedBox(height: 20),
                  const Icon(Icons.bookmark_border, color: Colors.white, size: 29),
                  const SizedBox(height: 20),
                  const Icon(Icons.volume_up_outlined, color: Colors.white, size: 27),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShortsMetric extends StatelessWidget {
  const _ShortsMetric({required this.icon, required this.count});

  final IconData icon;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: Colors.white, size: 29),
        const SizedBox(height: 4),
        Text(
          count.toString(),
          style: const TextStyle(color: Colors.white, fontSize: 12),
        ),
      ],
    );
  }
}

class _ShortsMessage extends StatelessWidget {
  const _ShortsMessage({
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.play_circle_outline, color: Colors.white70, size: 54),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
