import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/auth/auth_session_aware_state.dart';
import '../../../core/l10n/app_strings.dart';
import '../data/post_collection_repository.dart';

class CollectionDetailScreen extends StatefulWidget {
  const CollectionDetailScreen({super.key, required this.collectionId});
  final String collectionId;

  @override
  State<CollectionDetailScreen> createState() => _CollectionDetailScreenState();
}

class _CollectionDetailScreenState extends State<CollectionDetailScreen> with AuthSessionAwareState<CollectionDetailScreen> {
  late Future<PostCollection> _future;
  String? _activeUserId;

  @override
  void initState() {
    super.initState();
    _activeUserId = AuthService.instance.currentUser?.id;
    _future = PostCollectionRepository().fetch(widget.collectionId);
  }

  @override
  void onAuthSessionChanged(AuthSessionChange change) {
    if (!mounted) return;
    final currentUserId = change.currentUserId;
    if (currentUserId == _activeUserId) return;
    _activeUserId = currentUserId;
    // Re-run the collection and every member read under the new identity.
    // FutureBuilder shows its loading state while RLS is evaluated again.
    setState(() => _future = PostCollectionRepository().fetch(widget.collectionId));
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _edit() async {
    await context.push('/collections/${widget.collectionId}/edit');
    if (!mounted) return;
    setState(() => _future = PostCollectionRepository().fetch(widget.collectionId));
  }

  @override
  Widget build(BuildContext context) {
    final zh = AppStrings.of(context).isZh;
    return Scaffold(
      appBar: AppBar(
        title: Text(zh ? '合集' : 'Collection'),
        actions: [
          FutureBuilder<PostCollection>(
            key: ValueKey(AuthService.instance.currentUser?.id),
            future: _future,
            builder: (context, snapshot) {
              final userId = AuthService.instance.currentUser?.id;
              if (!snapshot.hasData || userId != snapshot.data!.ownerId) {
                return const SizedBox.shrink();
              }
              return IconButton(
                tooltip: zh ? '编辑合集' : 'Edit collection',
                onPressed: _edit,
                icon: const Icon(Icons.edit_outlined),
              );
            },
          ),
        ],
      ),
      body: FutureBuilder<PostCollection>(
        key: ValueKey(AuthService.instance.currentUser?.id),
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Center(child: Text(zh ? '合集暂时无法打开。' : 'Could not open this collection.'));
          }
          final collection = snapshot.data!;
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (collection.coverUrl != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: AspectRatio(
                            aspectRatio: 16 / 9,
                            child: Image.network(
                              collection.coverUrl!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => _coverPlaceholder(context),
                            ),
                          ),
                        )
                      else
                        _coverPlaceholder(context),
                      const SizedBox(height: 16),
                      Text(collection.title, style: Theme.of(context).textTheme.headlineSmall),
                      if (collection.description?.trim().isNotEmpty == true) ...[
                        const SizedBox(height: 8),
                        Text(collection.description!),
                      ],
                      const SizedBox(height: 8),
                      Text('${collection.items.length} ${zh ? '件作品' : 'posts'} · ${collection.collectionType == 'videos' ? (zh ? '视频合集' : 'Video series') : (zh ? '作品集' : 'Works collection')}'),
                      if (collection.collectionType == 'videos' && collection.items.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _VideoCollectionPlayer(items: collection.items, isZh: zh),
                      ],
                      const Divider(height: 28),
                    ],
                  ),
                ),
              ),
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final post = collection.items[index];
                    return ListTile(
                      onTap: () => context.push('/posts/${post.id}'),
                      leading: post.thumbnailUrl == null
                          ? CircleAvatar(child: Text('${index + 1}'))
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: Image.network(post.thumbnailUrl!, width: 54, height: 54, fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => CircleAvatar(child: Text('${index + 1}'))),
                            ),
                      title: Text(post.title.trim().isEmpty ? (zh ? '无标题作品' : 'Untitled post') : post.title),
                      subtitle: Text(_typeLabel(post.contentType, zh)),
                      trailing: collection.collectionType == 'videos'
                          ? const Icon(Icons.play_circle_outline)
                          : null,
                    );
                  },
                  childCount: collection.items.length,
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          );
        },
      ),
    );
  }

  Widget _coverPlaceholder(BuildContext context) => AspectRatio(
        aspectRatio: 16 / 9,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Center(child: Icon(Icons.collections_bookmark_outlined, size: 44)),
        ),
      );

  String _typeLabel(String type, bool zh) => switch (type) {
    'short_video' => zh ? '短视频' : 'Short video',
    'video' => zh ? '长视频' : 'Video',
    'image_text' => zh ? '图文' : 'Image & text',
    'text' => zh ? '文字动态' : 'Text post',
    'live' => zh ? '直播' : 'Live',
    'product' => zh ? '商品' : 'Product',
    _ => type,
  };
}

class _VideoCollectionPlayer extends StatefulWidget {
  const _VideoCollectionPlayer({required this.items, required this.isZh});
  final List<CollectionPost> items;
  final bool isZh;

  @override
  State<_VideoCollectionPlayer> createState() => _VideoCollectionPlayerState();
}

class _VideoCollectionPlayerState extends State<_VideoCollectionPlayer>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  int _index = 0;
  int _loadToken = 0;
  bool _loading = true;
  bool _failed = false;
  bool _advanceQueued = false;
  bool _resumed = true;
  bool _userPaused = false;

  CollectionPost get _current => widget.items[_index];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _resumed = WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _loadCurrent();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (_resumed && !_userPaused) {
      controller.play();
    } else {
      controller.pause();
    }
  }

  Future<void> _loadCurrent() async {
    final token = ++_loadToken;
    final previous = _controller;
    _controller = null;
    previous?.removeListener(_handleVideoProgress);
    await previous?.dispose();
    if (!mounted || token != _loadToken) return;
    setState(() {
      _loading = true;
      _failed = false;
      _advanceQueued = false;
    });
    final url = _current.mediaUrl;
    if (url == null || url.isEmpty) {
      if (mounted && token == _loadToken) setState(() { _loading = false; _failed = true; });
      return;
    }
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    _controller = controller;
    try {
      await controller.initialize();
      if (!mounted || token != _loadToken) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(false);
      controller.addListener(_handleVideoProgress);
      setState(() => _loading = false);
      if (_resumed) await controller.play();
    } catch (_) {
      if (mounted && token == _loadToken) setState(() { _loading = false; _failed = true; });
    }
  }

  void _handleVideoProgress() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isCompleted && !_advanceQueued && _index < widget.items.length - 1) {
      _advanceQueued = true;
      _next();
    }
  }

  Future<void> _next() async {
    if (_index >= widget.items.length - 1) return;
    setState(() { _index++; _userPaused = false; });
    await _loadCurrent();
  }

  Future<void> _previous() async {
    if (_index <= 0) return;
    setState(() { _index--; _userPaused = false; });
    await _loadCurrent();
  }

  @override
  void dispose() {
    _loadToken++;
    WidgetsBinding.instance.removeObserver(this);
    _controller?.removeListener(_handleVideoProgress);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: controller?.value.isInitialized == true
                ? controller!.value.aspectRatio
                : 16 / 9,
            child: ColoredBox(
              color: Colors.black,
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: Colors.white))
                  : _failed || controller == null
                      ? Center(child: Text(widget.isZh ? '此视频暂时无法播放' : 'This video is unavailable', style: const TextStyle(color: Colors.white)))
                      : VideoPlayer(controller),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            IconButton(
              onPressed: _index == 0 ? null : _previous,
              icon: const Icon(Icons.skip_previous),
              tooltip: widget.isZh ? '上一个' : 'Previous',
            ),
            if (controller != null && controller.value.isInitialized)
              IconButton(
                onPressed: () {
                  if (controller.value.isPlaying) {
                    setState(() => _userPaused = true);
                    controller.pause();
                  } else {
                    setState(() => _userPaused = false);
                    controller.play();
                  }
                },
                icon: Icon(controller.value.isPlaying ? Icons.pause : Icons.play_arrow),
              ),
            IconButton(
              onPressed: _index == widget.items.length - 1 ? null : _next,
              icon: const Icon(Icons.skip_next),
              tooltip: widget.isZh ? '下一个' : 'Next',
            ),
            const Spacer(),
            Text('${_index + 1}/${widget.items.length}'),
          ],
        ),
        Text(
          _current.title.trim().isEmpty
              ? (widget.isZh ? '第 ${_index + 1} 个视频' : 'Video ${_index + 1}')
              : _current.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall,
        ),
      ],
    );
  }
}
