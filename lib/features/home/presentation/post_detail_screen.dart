import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/feed_post.dart';
import '../data/feed_repository.dart';
import '../../shorts/data/shorts_comment.dart';
import '../../profile/data/watch_history_repository.dart';

class PostDetailScreen extends StatefulWidget {
  const PostDetailScreen({super.key, required this.postId});

  final String postId;

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen>
    with WidgetsBindingObserver {
  final _repository = FeedRepository();
  FeedPost? _post;
  VideoPlayerController? _videoController;
  bool _loading = true;
  bool _liked = false;
  bool _saved = false;
  bool _busy = false;
  late int _likeCount;
  late int _commentCount;
  bool _appResumed = true;
  bool _videoFailed = false;
  bool _videoInitializing = false;
  String? _error;
  String? _activeUserId;
  int _loadGeneration = 0;

  bool get _isVideo =>
      _post?.contentType == 'video' || _post?.contentType == 'short_video';

  bool get _isAudio => _post?.contentType == 'audio';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _activeUserId = AuthService.instance.currentUser?.id;
    AuthService.instance.addListener(_authChanged);
    _appResumed =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _load();
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_authChanged);
    WidgetsBinding.instance.removeObserver(this);
    _videoController?.dispose();
    super.dispose();
  }

  void _authChanged() {
    if (!mounted) return;
    final currentUserId = AuthService.instance.currentUser?.id;
    if (currentUserId == _activeUserId) return;
    _activeUserId = currentUserId;
    _loadGeneration++;
    final previousController = _videoController;
    _videoController = null;
    if (previousController != null) {
      unawaited(previousController.dispose());
    }
    setState(() {
      // Clear private post content immediately. A new session must pass RLS
      // again before any previously loaded text or media is displayed.
      _post = null;
      _liked = false;
      _saved = false;
      _busy = false;
      _loading = true;
      _videoFailed = false;
      _videoInitializing = false;
      _error = null;
    });
    _load();
  }

  bool _isCurrentLoad(int generation, AuthSessionSnapshot session) =>
      mounted &&
      generation == _loadGeneration &&
      AuthService.instance.isCurrentIdentity(session);

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    final session = AuthService.instance.sessionSnapshot;
    final requestedUserId = session.userId;
    try {
      final post = await _repository.fetchPostById(widget.postId);
      if (!_isCurrentLoad(generation, session)) return;
      if (post == null) {
        setState(() {
          _loading = false;
          _error = AppStrings.of(context).isZh
              ? '作品不存在或当前不可见。'
              : 'This post is unavailable.';
        });
        return;
      }
      setState(() {
        _post = post;
        _likeCount = post.likeCount;
        _commentCount = post.commentCount;
        _videoFailed = false;
        _videoInitializing = (_isVideo || _isAudio) && post.mediaUrl?.isNotEmpty == true;
        _loading = false;
      });
      if (requestedUserId != null) {
        unawaited(WatchHistoryRepository().recordView(
          post.id,
          expectedUserId: requestedUserId,
        ));
      }
      if ((_isVideo || _isAudio) && post.mediaUrl?.isNotEmpty == true) {
        await _initializeVideo(post.mediaUrl!, generation, session);
      }
      if (!_isCurrentLoad(generation, session)) return;
      await _loadEngagement(expectedUserId: requestedUserId, generation: generation);
    } catch (_) {
      if (!_isCurrentLoad(generation, session)) return;
      setState(() {
        _loading = false;
        _error = AppStrings.of(context).isZh
            ? '作品加载失败，请稍后重试。'
            : 'Could not load this post. Please try again.';
      });
    }
  }

  void _refreshAudioProgress() {
    if (mounted && _isAudio) setState(() {});
  }

  Future<void> _initializeVideo(
    String url,
    int generation,
    AuthSessionSnapshot session,
  ) async {
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    _videoController = controller;
    try {
      await controller.initialize();
      if (_isAudio) controller.addListener(_refreshAudioProgress);
      if (!_isCurrentLoad(generation, session)) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(false);
      if (!_isCurrentLoad(generation, session)) {
        await controller.dispose();
        return;
      }
      setState(() {
        _videoInitializing = false;
        _videoFailed = false;
      });
      if (!_appResumed) await controller.pause();
    } catch (_) {
      if (_isCurrentLoad(generation, session)) {
        setState(() {
          if (identical(_videoController, controller)) {
            _videoController = null;
          }
          _videoInitializing = false;
          _videoFailed = true;
        });
      }
      await controller.dispose();
    }
  }

  Future<void> _retryVideo() async {
    if (_videoInitializing) return;
    final generation = ++_loadGeneration;
    final session = AuthService.instance.sessionSnapshot;
    final previousController = _videoController;
    _videoController = null;
    setState(() {
      _videoFailed = false;
      _videoInitializing = true;
    });
    if (previousController != null) {
      await previousController.dispose();
    }
    if (!_isCurrentLoad(generation, session)) return;

    try {
      // Refresh the post first so a retry also obtains a fresh signed Storage URL.
      final refreshedPost = await _repository.fetchPostById(widget.postId);
      if (!_isCurrentLoad(generation, session)) return;
      final mediaUrl = refreshedPost?.mediaUrl;
      if (refreshedPost == null || mediaUrl == null || mediaUrl.isEmpty) {
        setState(() {
          _videoInitializing = false;
          _videoFailed = true;
        });
        return;
      }
      setState(() => _post = refreshedPost);
      await _initializeVideo(mediaUrl, generation, session);
    } catch (_) {
      if (_isCurrentLoad(generation, session)) {
        setState(() {
          _videoInitializing = false;
          _videoFailed = true;
        });
      }
    }
  }

  Future<void> _loadEngagement({
    String? expectedUserId,
    int? generation,
  }) async {
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (userId == null || (expectedUserId != null && userId != expectedUserId)) {
      if (mounted && AuthService.instance.currentUser?.id == null) {
        setState(() { _liked = false; _saved = false; });
      }
      return;
    }
    try {
      final values = await Future.wait([
        _repository.hasLiked(widget.postId, expectedUserId: userId),
        _repository.hasBookmarked(widget.postId, expectedUserId: userId),
      ]);
      if (!mounted || !AuthService.instance.isCurrentSession(session) ||
          (generation != null && generation != _loadGeneration)) return;
      setState(() {
        _liked = values[0];
        _saved = values[1];
      });
    } catch (_) {
      // Engagement state is optional; it must not block reading a post.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    final controller = _videoController;
    if (controller == null || !controller.value.isInitialized) return;
    if (_appResumed) {
      // Do not resume automatically after the app returns from background.
      return;
    }
    controller.pause();
  }

  Future<bool> _ensureSignedIn(String reason) async {
    if (AuthService.instance.isSignedIn) return true;
    return requireSignIn(context, reason: reason);
  }

  Future<void> _toggleLike() async {
    if (_busy || !await _ensureSignedIn('like')) return;
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (userId == null) return;
    setState(() => _busy = true);
    try {
      final value = await _repository.toggleLike(widget.postId, expectedUserId: userId);
      if (!mounted || !AuthService.instance.isCurrentSession(session)) return;
      final counts = await _repository.fetchPostCounts(widget.postId);
      if (!mounted || !AuthService.instance.isCurrentSession(session)) return;
      setState(() {
        _liked = value;
        _likeCount = counts?.likeCount ??
            (_likeCount + (value ? 1 : -1)).clamp(0, 1 << 31).toInt();
        if (counts != null) _commentCount = counts.commentCount;
      });
    } catch (_) {
      if (mounted && AuthService.instance.isCurrentSession(session)) _showError();
    } finally {
      if (mounted && AuthService.instance.isCurrentSession(session)) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _toggleSave() async {
    if (_busy || !await _ensureSignedIn('bookmark')) return;
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (userId == null) return;
    setState(() => _busy = true);
    try {
      final value = await _repository.toggleBookmark(widget.postId, expectedUserId: userId);
      if (!mounted || !AuthService.instance.isCurrentSession(session)) return;
      setState(() => _saved = value);
    } catch (_) {
      if (mounted && AuthService.instance.isCurrentSession(session)) _showError();
    } finally {
      if (mounted && AuthService.instance.isCurrentSession(session)) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _removeNearbyLocation() async {
    final post = _post;
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (post == null || userId == null || post.authorId != userId) return;
    final zh = AppStrings.of(context).isZh;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(zh ? '移除附近位置？' : 'Remove Nearby location?'),
        content: Text(zh
            ? '这条作品将不再出现在附近频道。作品本身不会被删除。'
            : 'This post will no longer appear in Nearby. The post itself will remain.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(zh ? '取消' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(zh ? '移除' : 'Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted ||
        !AuthService.instance.isCurrentSession(session)) return;
    try {
      await _repository.removeNearbyLocation(post.id, expectedUserId: userId);
      if (!mounted || !AuthService.instance.isCurrentSession(session)) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(zh ? '已移除附近位置' : 'Nearby location removed')),
      );
    } catch (_) {
      if (mounted && AuthService.instance.isCurrentSession(session)) _showError();
    }
  }

  void _showError() {
    if (!mounted) return;
    final zh = AppStrings.of(context).isZh;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(zh ? '操作失败，请稍后重试。' : 'Action failed. Please try again.')),
    );
  }

  Future<void> _openComments() async {
    final post = _post;
    if (post == null) return;
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _PostCommentsSheet(postId: post.id, repository: _repository),
    );
    if (created == true && mounted) {
      final counts = await _repository.fetchPostCounts(post.id);
      if (!mounted) return;
      setState(() {
        _commentCount = counts?.commentCount ?? (_commentCount + 1);
        if (counts != null) _likeCount = counts.likeCount;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = AppStrings.of(context).isZh;
    final post = _post;
    return Scaffold(
      appBar: AppBar(
        title: Text(zh ? '作品详情' : 'Post'),
        actions: [
          if (post != null &&
              AuthService.instance.currentUser?.id == post.authorId)
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'remove_nearby_location') {
                  _removeNearbyLocation();
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'remove_nearby_location',
                  child: Text(zh ? '移除附近位置' : 'Remove Nearby location'),
                ),
              ],
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!),
                      TextButton(onPressed: _load, child: Text(zh ? '重试' : 'Retry')),
                    ],
                  ),
                )
              : post == null
                  ? const SizedBox.shrink()
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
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
                                      backgroundImage: post.avatarUrl == null
                                          ? null
                                          : NetworkImage(post.avatarUrl!),
                                      child: post.avatarUrl == null
                                          ? const Icon(Icons.person_outline)
                                          : null,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(post.authorName,
                                              style: const TextStyle(fontWeight: FontWeight.w600)),
                                          Text('@${post.username}',
                                              style: Theme.of(context).textTheme.bodySmall),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Text(_dateLabel(post.createdAt)),
                          ],
                        ),
                        if (post.title.trim().isNotEmpty) ...[
                          const SizedBox(height: 18),
                          Text(post.title, style: Theme.of(context).textTheme.titleLarge),
                        ],
                        if (post.description?.trim().isNotEmpty == true) ...[
                          const SizedBox(height: 10),
                          Text(post.description!),
                        ],
                        if (_isVideo) ...[
                          const SizedBox(height: 18),
                          _videoContent(zh),
                        ] else if (_isAudio) ...[
                          const SizedBox(height: 18),
                          _audioContent(zh),
                        ] else if (post.mediaUrls.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          ...post.mediaUrls.map((url) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.network(
                                    url,
                                    fit: BoxFit.contain,
                                    width: double.infinity,
                                    errorBuilder: (_, __, ___) => const SizedBox(
                                      height: 180,
                                      child: Center(child: Icon(Icons.broken_image_outlined)),
                                    ),
                                  ),
                                ),
                              )),
                        ],
                        const Divider(height: 30),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _ActionButton(
                              icon: _liked ? Icons.favorite : Icons.favorite_border,
                              label: _likeCount.toString(),
                              active: _liked,
                              onTap: _busy ? null : _toggleLike,
                            ),
                            _ActionButton(
                              icon: Icons.mode_comment_outlined,
                              label: _commentCount.toString(),
                              onTap: _openComments,
                            ),
                            _ActionButton(
                              icon: _saved ? Icons.bookmark : Icons.bookmark_border,
                              label: zh ? '收藏' : 'Save',
                              active: _saved,
                              onTap: _busy ? null : _toggleSave,
                            ),
                          ],
                        ),
                      ],
                    ),
    );
  }

  Widget _videoContent(bool zh) {
    final controller = _videoController;
    if (controller == null || !controller.value.isInitialized) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: ColoredBox(
          color: Colors.black12,
          child: Center(
            child: _videoFailed
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline, size: 36),
                      const SizedBox(height: 8),
                      Text(zh ? '视频加载失败' : 'Video failed to load'),
                      TextButton(
                        onPressed: _videoInitializing ? null : _retryVideo,
                        child: Text(zh ? '重试播放' : 'Retry playback'),
                      ),
                    ],
                  )
                : const CircularProgressIndicator(),
          ),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: controller.value.aspectRatio,
        child: Stack(
          alignment: Alignment.center,
          children: [
            VideoPlayer(controller),
            IconButton.filledTonal(
              onPressed: () async {
                if (controller.value.isPlaying) {
                  await controller.pause();
                } else {
                  await controller.play();
                }
                if (mounted) setState(() {});
              },
              iconSize: 34,
              icon: Icon(controller.value.isPlaying ? Icons.pause : Icons.play_arrow),
            ),
          ],
        ),
      ),
    );
  }

  Widget _audioContent(bool zh) {
    final controller = _videoController;
    if (controller == null || !controller.value.isInitialized) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              const Icon(Icons.headphones_rounded, size: 42),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  _videoFailed
                      ? (zh ? '音频加载失败' : 'Audio failed to load')
                      : (zh ? '正在加载音频...' : 'Loading audio...'),
                ),
              ),
              if (_videoFailed)
                TextButton(
                  onPressed: _videoInitializing ? null : _retryVideo,
                  child: Text(zh ? '重试' : 'Retry'),
                )
              else
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ),
      );
    }

    final duration = controller.value.duration;
    final position = controller.value.position;
    String clock(Duration value) {
      final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
      final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
      final hours = value.inHours;
      return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Row(
              children: [
                const Icon(Icons.graphic_eq_rounded, size: 38),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _post?.title.trim().isNotEmpty == true
                        ? _post!.title
                        : (zh ? '音频播放' : 'Audio playback'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: controller.value.isPlaying
                      ? (zh ? '暂停' : 'Pause')
                      : (zh ? '播放' : 'Play'),
                  onPressed: () async {
                    if (controller.value.isPlaying) {
                      await controller.pause();
                    } else {
                      await controller.play();
                    }
                    if (mounted) setState(() {});
                  },
                  icon: Icon(controller.value.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            VideoProgressIndicator(
              controller,
              allowScrubbing: true,
              padding: const EdgeInsets.symmetric(vertical: 8),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(clock(position), style: Theme.of(context).textTheme.bodySmall),
                Text(clock(duration), style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _dateLabel(DateTime date) {
    final local = date.toLocal();
    return '${local.year}/${local.month}/${local.day}';
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) => TextButton.icon(
        onPressed: onTap,
        icon: Icon(icon, color: active ? Colors.redAccent : null),
        label: Text(label),
      );
}

class _PostCommentsSheet extends StatefulWidget {
  const _PostCommentsSheet({required this.postId, required this.repository});

  final String postId;
  final FeedRepository repository;

  @override
  State<_PostCommentsSheet> createState() => _PostCommentsSheetState();
}

class _PostCommentsSheetState extends State<_PostCommentsSheet> {
  final _text = TextEditingController();
  List<ShortsComment> _comments = [];
  bool _loading = true;
  bool _sending = false;
  String? _activeUserId;

  @override
  void initState() {
    super.initState();
    _activeUserId = AuthService.instance.currentUser?.id;
    AuthService.instance.addListener(_authChanged);
    _load();
  }

  void _authChanged() {
    if (!mounted) return;
    final currentUserId = AuthService.instance.currentUser?.id;
    if (currentUserId == _activeUserId) return;
    // Close the comment sheet rather than leave comments from the previous
    // account visible over a newly authenticated session.
    Navigator.of(context).pop(false);
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_authChanged);
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final result = await widget.repository.fetchShortsComments(widget.postId);
      if (mounted) setState(() { _comments = result; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final value = _text.text.trim();
    if (value.isEmpty || _sending) return;
    if (!AuthService.instance.isSignedIn) {
      final allowed = await requireSignIn(context, reason: 'comment');
      if (!allowed || !mounted) return;
    }
    final userId = AuthService.instance.currentUser?.id;
    if (userId == null) return;
    final session = AuthService.instance.sessionSnapshot;
    setState(() => _sending = true);
    try {
      await widget.repository.addShortsComment(
        widget.postId,
        value,
        expectedUserId: userId,
      );
      if (!mounted || !AuthService.instance.isCurrentSession(session)) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted || !AuthService.instance.isCurrentSession(session)) return;
      final zh = AppStrings.of(context).isZh;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(zh ? '评论发送失败。' : 'Could not send comment.')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = AppStrings.of(context).isZh;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.72,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(zh ? '评论' : 'Comments',
                        style: Theme.of(context).textTheme.titleMedium),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _comments.isEmpty
                      ? Center(child: Text(zh ? '还没有评论' : 'No comments yet'))
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: _comments.length,
                          itemBuilder: (_, index) {
                            final item = _comments[index];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                backgroundImage: item.avatarUrl == null
                                    ? null
                                    : NetworkImage(item.avatarUrl!),
                                child: item.avatarUrl == null
                                    ? const Icon(Icons.person_outline)
                                    : null,
                              ),
                              title: Text(item.displayName.isEmpty
                                  ? '@${item.username}'
                                  : item.displayName),
                              subtitle: Text(item.content),
                            );
                          },
                        ),
            ),
            const Divider(height: 1),
            Padding(
              padding: EdgeInsets.fromLTRB(
                  12, 8, 12, MediaQuery.viewInsetsOf(context).bottom + 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _text,
                      minLines: 1,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: zh ? '写下评论…' : 'Write a comment…',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _sending ? null : _send,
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
    );
  }
}
