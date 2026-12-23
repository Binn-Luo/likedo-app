import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../home/data/feed_post.dart';
import '../../home/data/feed_repository.dart';
import '../data/nearby_location_service.dart';

class NearbyScreen extends StatefulWidget {
  const NearbyScreen({super.key});

  @override
  State<NearbyScreen> createState() => _NearbyScreenState();
}

class _NearbyScreenState extends State<NearbyScreen> {
  final _location = const NearbyLocationService();
  final _repository = FeedRepository();
  final _scrollController = ScrollController();

  NearbyLocationStatus? _status;
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  NearbyCoordinates? _coordinates;
  List<FeedPost> _posts = [];
  int _requestToken = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.extentAfter < 520) {
      _load();
    }
  }

  Future<void> _load({
    bool reset = false,
    bool requestPermission = false,
  }) async {
    if ((!reset && (_loading || _loadingMore || !_hasMore)) ||
        (!requestPermission && _coordinates == null)) {
      return;
    }

    final token = reset ? ++_requestToken : _requestToken;
    if (mounted) {
      setState(() {
        if (reset) {
          _loading = true;
          _loadingMore = false;
          _error = null;
          _hasMore = true;
          _posts = [];
        } else {
          _loadingMore = true;
        }
      });
    }

    try {
      if (requestPermission || _coordinates == null) {
        final result = await _location.requestApproximateLocation();
        if (!mounted || token != _requestToken) return;
        if (result.coordinates == null) {
          setState(() {
            _status = result.status;
            _loading = false;
            _loadingMore = false;
            _hasMore = false;
          });
          return;
        }
        _coordinates = result.coordinates;
        _status = result.status;
      }

      final page = await _repository.fetchNearbyPage(
        latitude: _coordinates!.latitude,
        longitude: _coordinates!.longitude,
        offset: reset ? 0 : _posts.length,
      );
      if (!mounted || token != _requestToken) return;
      setState(() {
        if (reset) _posts = [];
        _posts = [..._posts, ...page];
        _hasMore = page.length == FeedRepository.nearbyPageSize;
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

  String _message(bool zh) {
    switch (_status) {
      case NearbyLocationStatus.serviceDisabled:
        return zh
            ? '设备定位服务已关闭。开启定位后，LikeDo 才能按大致距离推荐公开内容。'
            : 'Location services are off. Turn them on to discover public posts by approximate distance.';
      case NearbyLocationStatus.permissionDenied:
        return zh
            ? '你尚未允许位置访问。附近频道不会在后台持续追踪你。'
            : 'Location access was not granted. Nearby does not track you in the background.';
      case NearbyLocationStatus.permissionDeniedForever:
        return zh
            ? '位置权限已被系统禁止，请到系统设置中手动开启。'
            : 'Location permission is blocked. Enable it in system settings.';
      case NearbyLocationStatus.unavailable:
        return zh
            ? '暂时无法获取大致位置，请检查设备设置后重试。'
            : 'Approximate location is unavailable. Check device settings and retry.';
      case NearbyLocationStatus.granted:
      case null:
        return zh
            ? '只使用本次附近查询所需的大致位置。设备位置会先降精度，不会显示你的精确坐标。'
            : 'Only an approximate location is used for this nearby search. Coordinates are coarsened and never shown on posts.';
    }
  }

  Future<void> _retryLocation() async {
    _coordinates = null;
    _status = null;
    await _load(reset: true, requestPermission: true);
  }

  @override
  Widget build(BuildContext context) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    if (_loading && _posts.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_coordinates == null) {
      return _LocationPrompt(
        message: _message(zh),
        actionLabel: _status == NearbyLocationStatus.permissionDeniedForever
            ? (zh ? '打开应用设置' : 'Open app settings')
            : _status == NearbyLocationStatus.serviceDisabled
                ? (zh ? '打开定位设置' : 'Location settings')
                : (zh ? '允许位置访问' : 'Allow location access'),
        onAction: () async {
          if (_status == NearbyLocationStatus.permissionDeniedForever) {
            await _location.openAppSettings();
            if (mounted) setState(() => _status = NearbyLocationStatus.permissionDenied);
          } else if (_status == NearbyLocationStatus.serviceDisabled) {
            await _location.openLocationSettings();
            if (mounted) setState(() => _status = NearbyLocationStatus.permissionDenied);
          } else {
            await _retryLocation();
          }
        },
      );
    }

    if (_error != null && _posts.isEmpty) {
      return _LocationPrompt(
        message: zh ? '附近内容暂时无法加载，请稍后重试。' : 'Nearby posts could not be loaded. Try again.',
        actionLabel: zh ? '重试' : 'Retry',
        onAction: () => _load(reset: true),
      );
    }

    if (_posts.isEmpty) {
      return RefreshIndicator(
        onRefresh: _retryLocation,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 100),
            Icon(Icons.location_searching, size: 48,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
            const SizedBox(height: 14),
            Center(child: Text(zh ? '附近暂时没有公开内容' : 'No public posts nearby yet')),
            const SizedBox(height: 8),
            Center(child: Text(
              zh ? '创作者可在发布时主动选择分享大致位置。' : 'Creators can choose to share an approximate area when publishing.',
              style: Theme.of(context).textTheme.bodySmall,
            )),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _retryLocation,
      child: ListView.builder(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
        itemCount: _posts.length + (_loadingMore || _error != null ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= _posts.length) {
            return Padding(
              padding: const EdgeInsets.all(18),
              child: Center(
                child: _error != null
                    ? TextButton(
                        onPressed: _load,
                        child: Text(zh ? '加载失败，点击重试' : 'Load failed. Retry'),
                      )
                    : const CircularProgressIndicator(),
              ),
            );
          }
          final post = _posts[index];
          final image = post.thumbnailUrl ?? post.mediaUrl;
          return Card(
            clipBehavior: Clip.antiAlias,
            margin: const EdgeInsets.only(bottom: 12),
            child: InkWell(
              onTap: () => context.push('/posts/${post.id}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (image != null)
                    Image.network(
                      image,
                      width: double.infinity,
                      height: 190,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox(
                        height: 100,
                        child: Center(child: Icon(Icons.broken_image_outlined)),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(post.authorName,
                            style: Theme.of(context).textTheme.labelMedium),
                        if (post.title.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(post.title,
                              style: Theme.of(context).textTheme.titleMedium),
                        ],
                        if (post.description?.isNotEmpty == true) ...[
                          const SizedBox(height: 4),
                          Text(post.description!,
                              maxLines: 3, overflow: TextOverflow.ellipsis),
                        ],
                        const SizedBox(height: 6),
                        Text(
                          zh ? '附近公开内容' : 'Public nearby post',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LocationPrompt extends StatelessWidget {
  const _LocationPrompt({
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.location_on_outlined, size: 48),
              const SizedBox(height: 16),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: onAction, child: Text(actionLabel)),
            ],
          ),
        ),
      );
}
