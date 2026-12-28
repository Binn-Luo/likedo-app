import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/auth/auth_session_aware_state.dart';
import '../../../core/config/app_config.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../app/tab_refresh_controller.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../../home/data/feed_post.dart';
import '../../home/data/feed_repository.dart';
import '../data/shorts_comment.dart';
import '../data/shorts_session_guard.dart';
import '../data/shorts_share_content.dart';
import '../../profile/data/watch_history_repository.dart';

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
  String? _lastRecordedPostId;
  String? _error;
  int _requestToken = 0;

  VoidCallback? _removeAuthSessionListener;

  @override
  void initState() {
    super.initState();
    TabRefreshController.listenable(1).addListener(_refreshFeed);
    _removeAuthSessionListener =
        AuthService.instance.addSessionListener(_handleAuthChanged);
    _loadPage();
  }

  @override
  void dispose() {
    TabRefreshController.listenable(1).removeListener(_refreshFeed);
    _removeAuthSessionListener?.call();
    _removeAuthSessionListener = null;
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _loadPage() async {
    if (_loadingMore || !_hasMore) return;

    final requestToken = _requestToken;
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
      if (!mounted || requestToken != _requestToken) return;
      setState(() {
        _posts.addAll(page);
        _hasMore = page.length == 10;
        _loading = false;
        _loadingMore = false;
      });
      if (_posts.isNotEmpty) _recordCurrentPost();
    } catch (_) {
      if (!mounted || requestToken != _requestToken) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = AppStrings.of(context).isZh
            ? '短视频暂时无法加载，请检查网络后重试。'
            : 'Short videos could not be loaded. Check your connection and retry.';
      });
    }
  }

  void _refreshFeed() {
    if (!mounted) return;
    _requestToken++;
    if (_pageController.hasClients) _pageController.jumpToPage(0);
    setState(() {
      _posts.clear();
      _currentIndex = 0;
      _lastRecordedPostId = null;
      _loading = true;
      _loadingMore = false;
      _hasMore = true;
      _error = null;
    });
    _loadPage();
  }

  void _onPageChanged(int index) {
    setState(() => _currentIndex = index);
    _recordCurrentPost();
    if (index >= _posts.length - 2) {
      _loadPage();
    }
  }

  void _handleAuthChanged(AuthSessionChange change) {
    // Watch history is viewer-scoped. Subscribe only to identity transitions,
    // not ChangeNotifier token-refresh notifications, or the same viewer's
    // current post would be counted again on every token refresh.
    _lastRecordedPostId = null;
    _recordCurrentPost();
  }

  void _recordCurrentPost() {
    if (_currentIndex < 0 || _currentIndex >= _posts.length) return;
    final userId = AuthService.instance.currentUser?.id;
    if (userId == null) return;
    final post = _posts[_currentIndex];
    if (_lastRecordedPostId == post.id) return;
    _lastRecordedPostId = post.id;
    unawaited(WatchHistoryRepository().recordView(
      post.id,
      expectedUserId: userId,
    ));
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

class _ShortVideoPageState extends State<_ShortVideoPage>
    with WidgetsBindingObserver, AuthSessionAwareState<_ShortVideoPage> {
  final _repository = FeedRepository();
  VideoPlayerController? _controller;
  bool _ready = false;
  bool _failed = false;
  bool _appIsResumed = true;
  bool _muted = false;
  bool _isLiked = false;
  bool _isBookmarked = false;
  bool _isFollowing = false;
  bool _interactionBusy = false;
  bool _userPaused = false;
  bool _detailsOpen = false;
  late int _likeCount;
  late int _commentCount;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _appIsResumed =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _likeCount = widget.post.likeCount;
    _commentCount = widget.post.commentCount;
    _initializePlayer();
    _loadEngagementState();
  }

  @override
  void didUpdateWidget(covariant _ShortVideoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) {
      _syncPlayback();
    }
  }

  @override
  void onAuthSessionChanged(AuthSessionChange change) {
    if (!mounted) return;

    setState(() {
      _isLiked = false;
      _isBookmarked = false;
      _isFollowing = false;
      _interactionBusy = false;
      // A detail route opened under the previous identity must not leave the
      // player permanently paused when the route later returns.
      _detailsOpen = false;
    });
    if (change.currentUserId != null) _loadEngagementState();
  }

  Future<void> _loadEngagementState() async {
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (userId == null) {
      if (mounted) {
        setState(() {
          _isLiked = false;
          _isBookmarked = false;
          _isFollowing = false;
        });
      }
      return;
    }

    try {
      final results = await Future.wait([
        _repository.hasLiked(widget.post.id, expectedUserId: userId),
        _repository.hasBookmarked(widget.post.id, expectedUserId: userId),
        _repository.hasFollowed(widget.post.authorId, expectedUserId: userId),
      ]);
      if (!mounted || !isCurrentAuthSession(session)) return;
      setState(() {
        _isLiked = results[0];
        _isBookmarked = results[1];
        _isFollowing = results[2];
      });
    } catch (_) {
      // Reading engagement state must not block video playback.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appIsResumed = state == AppLifecycleState.resumed;
    _syncPlayback();
  }

  Future<void> _syncPlayback() async {
    final controller = _controller;
    if (!_ready || controller == null) return;

    if (widget.isActive && _appIsResumed && !_userPaused && !_detailsOpen) {
      if (!controller.value.isPlaying) await controller.play();
    } else if (controller.value.isPlaying) {
      await controller.pause();
    }
  }

  Future<void> _initializePlayer() async {
    final url = widget.post.mediaUrl;
    if (url == null || url.isEmpty) {
      _failed = true;
      return;
    }

    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    _controller = controller;

    try {
      await controller.initialize();
      await controller.setLooping(true);
      if (!mounted) return;
      setState(() => _ready = true);
      if (widget.isActive && _appIsResumed) {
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
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _togglePlayback() async {
    final controller = _controller;
    if (!_ready || controller == null) return;

    if (controller.value.isPlaying) {
      _userPaused = true;
      await controller.pause();
    } else {
      _userPaused = false;
      await controller.play();
    }
    if (mounted) setState(() {});
  }

  Future<bool> _ensureSignedIn(String reason) async {
    if (AuthService.instance.isSignedIn) return true;
    return requireSignIn(context, reason: reason);
  }

  void _showActionError() {
    if (!mounted) return;
    final isZh = AppStrings.of(context).isZh;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(isZh ? '操作失败，请稍后重试。' : 'Could not complete the action. Try again.'),
      ),
    );
  }

  Future<void> _toggleFollow() async {
    if (_interactionBusy || !await _ensureSignedIn('follow')) return;
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (userId == null || userId == widget.post.authorId) return;

    setState(() => _interactionBusy = true);
    try {
      final following = await _repository.toggleFollow(
        widget.post.authorId,
        expectedUserId: userId,
      );
      if (!mounted || !isCurrentAuthSession(session)) return;
      setState(() => _isFollowing = following);
    } catch (_) {
      if (mounted && isCurrentAuthSession(session)) _showActionError();
    } finally {
      if (mounted && isCurrentAuthSession(session)) {
        setState(() => _interactionBusy = false);
      }
    }
  }

  Future<void> _toggleLike() async {
    if (_interactionBusy || !await _ensureSignedIn('like')) return;
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (userId == null) return;

    setState(() => _interactionBusy = true);
    try {
      final liked = await _repository.toggleLike(widget.post.id, expectedUserId: userId);
      if (!mounted || !isCurrentAuthSession(session)) return;
      final counts = await _repository.fetchPostCounts(widget.post.id);
      if (!mounted || !isCurrentAuthSession(session)) return;
      setState(() {
        _isLiked = liked;
        _likeCount = counts?.likeCount ??
            (_likeCount + (liked ? 1 : -1)).clamp(0, 1 << 31).toInt();
        if (counts != null) _commentCount = counts.commentCount;
      });
    } catch (_) {
      if (mounted && isCurrentAuthSession(session)) _showActionError();
    } finally {
      if (mounted && isCurrentAuthSession(session)) setState(() => _interactionBusy = false);
    }
  }

  Future<void> _toggleBookmark() async {
    if (_interactionBusy || !await _ensureSignedIn('bookmark')) return;
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (userId == null) return;

    setState(() => _interactionBusy = true);
    try {
      final bookmarked = await _repository.toggleBookmark(widget.post.id, expectedUserId: userId);
      if (!mounted || !isCurrentAuthSession(session)) return;
      setState(() => _isBookmarked = bookmarked);
    } catch (_) {
      if (mounted && isCurrentAuthSession(session)) _showActionError();
    } finally {
      if (mounted && isCurrentAuthSession(session)) setState(() => _interactionBusy = false);
    }
  }

  bool _isCurrentShortsContext(
    AuthSessionSnapshot expectedSession,
    String expectedPostId,
  ) {
    return canApplyShortsAsyncResult(
      expectedSession: expectedSession,
      currentSession: AuthService.instance.sessionSnapshot,
      expectedPostId: expectedPostId,
      currentPostId: widget.post.id,
    );
  }

  Future<void> _openComments() async {
    final session = AuthService.instance.sessionSnapshot;
    final postId = widget.post.id;
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => _ShortsCommentsSheet(
        postId: postId,
        repository: _repository,
      ),
    );
    if (created != true ||
        !mounted ||
        !_isCurrentShortsContext(session, postId)) {
      return;
    }

    final counts = await _repository.fetchPostCounts(postId);
    if (!mounted || !_isCurrentShortsContext(session, postId)) return;
    setState(() {
      _commentCount = counts?.commentCount ?? (_commentCount + 1);
      if (counts != null) _likeCount = counts.likeCount;
    });
  }

  Future<void> _openDetails() async {
    final session = AuthService.instance.sessionSnapshot;
    final postId = widget.post.id;
    final controller = _controller;
    if (controller?.value.isPlaying == true) await controller?.pause();
    if (!mounted) return;
    if (!_isCurrentShortsContext(session, postId)) {
      await _syncPlayback();
      return;
    }

    setState(() => _detailsOpen = true);
    await context.push('/posts/$postId');
    if (!mounted) return;

    // If the viewer changed while the detail route was open, do not apply its
    // stale result, but do restore playback for the now-current session.
    if (!_isCurrentShortsContext(session, postId)) {
      setState(() => _detailsOpen = false);
      await _syncPlayback();
      return;
    }

    setState(() => _detailsOpen = false);
    await _syncPlayback();

    final counts = await _repository.fetchPostCounts(postId);
    if (!mounted || !_isCurrentShortsContext(session, postId)) return;
    if (counts != null) {
      setState(() {
        _likeCount = counts.likeCount;
        _commentCount = counts.commentCount;
      });
    }
  }

  Future<void> _toggleMute() async {
    final controller = _controller;
    if (!_ready || controller == null) return;
    final nextMuted = !_muted;
    await controller.setVolume(nextMuted ? 0 : 1);
    if (mounted) setState(() => _muted = nextMuted);
  }

  Future<void> _sharePost() async {
    final isZh = AppStrings.of(context).isZh;
    final post = widget.post;
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    try {
      await SharePlus.instance.share(
        ShareParams(
          title: post.title.isEmpty
              ? (isZh ? '分享 LikeDo 内容' : 'Share LikeDo content')
              : post.title,
          text: buildShortsShareText(
            username: post.username,
            title: post.title,
            description: post.description,
            isZh: isZh,
          ),
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      _showActionError();
    }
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
            Stack(
              fit: StackFit.expand,
              children: [
                if (post.thumbnailUrl != null && post.thumbnailUrl!.isNotEmpty)
                  Image.network(
                    post.thumbnailUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const ColoredBox(color: Colors.black),
                  )
                else
                  const ColoredBox(color: Colors.black),
                Center(
                  child: _failed
                      ? const Icon(Icons.error_outline, color: Colors.white70, size: 52)
                      : const CircularProgressIndicator(color: Colors.white70),
                ),
              ],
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
            right: 10,
            bottom: 34,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    onTap: () => context.push('/users/${post.authorId}'),
                    customBorder: const CircleBorder(),
                    child: CircleAvatar(
                      radius: 23,
                      backgroundColor: Colors.white24,
                      backgroundImage: post.avatarUrl == null
                          ? null
                          : NetworkImage(post.avatarUrl!),
                      child: post.avatarUrl == null
                          ? const Icon(Icons.person_outline, color: Colors.white)
                          : null,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (AuthService.instance.currentUser?.id != post.authorId) ...[
                    _ShortsAction(
                      icon: _isFollowing
                          ? Icons.person
                          : Icons.person_add_alt_1,
                      label: _isFollowing
                          ? (AppStrings.of(context).isZh ? '已关注' : 'Following')
                          : (AppStrings.of(context).isZh ? '关注' : 'Follow'),
                      color: _isFollowing ? Colors.white70 : Colors.white,
                      onPressed: _interactionBusy ? null : _toggleFollow,
                    ),
                    const SizedBox(height: 12),
                  ],
                  _ShortsAction(
                    icon: _isLiked ? Icons.favorite : Icons.favorite_border,
                    label: _likeCount.toString(),
                    color: _isLiked ? Colors.redAccent : Colors.white,
                    onPressed: _interactionBusy ? null : _toggleLike,
                  ),
                  const SizedBox(height: 12),
                  _ShortsAction(
                    icon: Icons.mode_comment_outlined,
                    label: _commentCount.toString(),
                    onPressed: _openComments,
                  ),
                  const SizedBox(height: 12),
                  _ShortsAction(
                    icon: _isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                    label: AppStrings.of(context).isZh ? '收藏' : 'Save',
                    color: _isBookmarked ? Colors.amber : Colors.white,
                    onPressed: _interactionBusy ? null : _toggleBookmark,
                  ),
                  const SizedBox(height: 12),
                  _ShortsAction(
                    icon: Icons.share_outlined,
                    label: AppStrings.of(context).isZh ? '分享' : 'Share',
                    onPressed: _sharePost,
                  ),
                  const SizedBox(height: 12),
                  _ShortsAction(
                    icon: Icons.info_outline,
                    label: AppStrings.of(context).isZh ? '详情' : 'Details',
                    onPressed: _openDetails,
                  ),
                  const SizedBox(height: 12),
                  _ShortsAction(
                    icon: _muted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
                    label: '',
                    onPressed: _toggleMute,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShortsAction extends StatelessWidget {
  const _ShortsAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.color = Colors.white,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 58,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: onPressed,
            visualDensity: VisualDensity.compact,
            icon: Icon(icon, color: color, size: 29),
          ),
          if (label.isNotEmpty)
            Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
        ],
      ),
    );
  }
}

class _ShortsCommentsSheet extends StatefulWidget {
  const _ShortsCommentsSheet({
    required this.postId,
    required this.repository,
  });

  final String postId;
  final FeedRepository repository;

  @override
  State<_ShortsCommentsSheet> createState() => _ShortsCommentsSheetState();
}

class _ShortsCommentsSheetState extends State<_ShortsCommentsSheet>
    with AuthSessionAwareState<_ShortsCommentsSheet> {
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
    // Invalidate every request started under the previous session revision.
    _requestToken++;
    if (!mounted) return;
    // A comment draft belongs to the identity that typed it. Never let it
    // remain in the composer after an account switch.
    _controller.clear();
    _focusNode.unfocus();
    setState(() {
      _comments = [];
      _sending = false;
      _loading = true;
      _error = null;
    });
    // Comments are public, so reload them for the new session, including
    // when the user has switched to guest browsing.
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
        _error = AppStrings.of(context).isZh
            ? '评论暂时无法加载。'
            : 'Comments could not be loaded.';
      });
    }
  }

  Future<void> _sendComment() async {
    if (_sending) return;
    if (!AuthService.instance.isSignedIn) {
      final allowed = await requireSignIn(context, reason: 'comment');
      if (!allowed || !mounted) return;
    }

    // Read the draft only after the auth prompt has closed. If the identity
    // changed while the prompt was open, the session listener has cleared it.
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
          !isCurrentAuthSession(session)) {
        return;
      }
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted ||
          requestToken != _requestToken ||
          !isCurrentAuthSession(session)) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppStrings.of(context).isZh
                ? '评论发送失败，请稍后重试。'
                : 'Comment could not be sent. Try again.',
          ),
        ),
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
                padding: const EdgeInsets.fromLTRB(18, 16, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        isZh ? '评论' : 'Comments',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      icon: const Icon(Icons.close),
                    ),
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
                            ? Center(
                                child: Text(
                                  isZh ? '还没有评论，来发表第一条吧。' : 'No comments yet. Start the conversation.',
                                ),
                              )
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
                                        backgroundImage: comment.avatarUrl == null
                                            ? null
                                            : NetworkImage(comment.avatarUrl!),
                                        child: comment.avatarUrl == null
                                            ? const Icon(Icons.person_outline, size: 18)
                                            : null,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              comment.displayName.isEmpty
                                                  ? '@${comment.username}'
                                                  : comment.displayName,
                                              style: Theme.of(context).textTheme.labelMedium,
                                            ),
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
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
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
                          hintText: isZh ? '说点什么...' : 'Add a comment...',
                          counterText: '',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _sending ? null : _sendComment,
                      icon: _sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send),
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
