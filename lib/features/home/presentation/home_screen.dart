import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/config/app_config.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _channel = 0;
  bool _showCategories = false;
  late Future<List<Map<String, dynamic>>> _posts;
  late Future<List<Map<String, dynamic>>> _products;

  @override
  void initState() {
    super.initState();
    _posts = _loadPosts();
    _products = _loadProducts();
  }

  Future<List<Map<String, dynamic>>> _loadPosts({bool following = false, bool liveOnly = false}) async {
    if (!AppConfig.supabaseConfigured) return [];
    final client = Supabase.instance.client;

    if (following) {
      final user = AuthService.instance.currentUser;
      if (user == null) return [];
      final followRows = await client
          .from('follows')
          .select('following_id')
          .eq('follower_id', user.id);
      final ids = followRows.map((row) => row['following_id'] as String).toList();
      if (ids.isEmpty) return [];
      final rows = await client
          .from('posts')
          .select('id, author_id, content_type, title, description, media_url, thumbnail_url, like_count, comment_count, created_at')
          .eq('visibility', 'public')
          .inFilter('author_id', ids)
          .order('created_at', ascending: false)
          .limit(30);
      return List<Map<String, dynamic>>.from(rows);
    }

    var query = client
        .from('posts')
        .select('id, author_id, content_type, title, description, media_url, thumbnail_url, like_count, comment_count, created_at')
        .eq('visibility', 'public');
    if (liveOnly) query = query.eq('content_type', 'live');
    final rows = await query.order('created_at', ascending: false).limit(30);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> _loadProducts() async {
    if (!AppConfig.supabaseConfigured) return [];
    final rows = await Supabase.instance.client
        .from('products')
        .select('id, title, description, price, currency, cover_image_url')
        .eq('status', 'active')
        .order('created_at', ascending: false)
        .limit(30);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _selectChannel(int index) async {
    if (index == 2 && !AuthService.instance.isSignedIn) {
      final signedIn = await requireSignIn(context, reason: 'following feed');
      if (!mounted || !signedIn) return;
    }
    setState(() {
      _channel = index;
      _showCategories = index == 0 && !_showCategories;
      if (index == 2) {
        _posts = _loadPosts(following: true);
      } else if (index == 3) {
        _posts = _loadPosts(liveOnly: true);
      } else if (index < 5) {
        _posts = _loadPosts();
      } else {
        _products = _loadProducts();
      }
    });
  }

  Future<void> _refresh() async {
    setState(() {
      if (_channel == 5) {
        _products = _loadProducts();
      } else if (_channel == 2) {
        _posts = _loadPosts(following: true);
      } else if (_channel == 3) {
        _posts = _loadPosts(liveOnly: true);
      } else {
        _posts = _loadPosts();
      }
    });
    try {
      if (_channel == 5) {
        await _products;
      } else {
        await _posts;
      }
    } catch (_) {
      // The FutureBuilder below presents the request error.
    }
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
        ? ['学习', '音乐', '电影', '综艺', '短剧', '游戏', '图文', '短视频', '长视频', '美食', '旅行', '科技', '运动', '摄影']
        : ['Learning', 'Music', 'Movies', 'Shows', 'Drama', 'Gaming', 'Photos', 'Shorts', 'Video', 'Food', 'Travel', 'Tech', 'Sports', 'Photography'];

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
                  children: List.generate(channels.length, (i) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: InkWell(
                        onTap: () => _selectChannel(i),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              channels[i],
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: _channel == i ? FontWeight.w700 : FontWeight.w400,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Container(
                              height: 2,
                              width: 18,
                              color: _channel == i
                                  ? Theme.of(context).colorScheme.primary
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
            IconButton(tooltip: 'Cast', onPressed: () {}, icon: const Icon(Icons.cast, size: 20)),
            IconButton(tooltip: 'Search', onPressed: () {}, icon: const Icon(Icons.search, size: 21)),
            IconButton(tooltip: 'Scan', onPressed: () {}, icon: const Icon(Icons.qr_code_scanner, size: 20)),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_showCategories && _channel == 0)
            SizedBox(
              height: 42,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: categories.length + 1,
                separatorBuilder: (_, __) => const SizedBox(width: 16),
                itemBuilder: (_, i) => Center(
                  child: Text(
                    i == categories.length ? (s.isZh ? '更多' : 'More') : categories[i],
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: _channel == 5
                  ? _buildProducts(s)
                  : _channel == 4
                      ? ListView(
                          children: [
                            const SizedBox(height: 120),
                            Center(
                              child: Text(s.isZh
                                  ? '附近内容需要开启位置服务后接入'
                                  : 'Nearby content requires location permission.'),
                            ),
                          ],
                        )
                      : _buildPosts(s),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPosts(AppStrings s) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _posts,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const ListView(children: [SizedBox(height: 180), Center(child: CircularProgressIndicator())]);
        }
        if (snapshot.hasError) {
          return ListView(children: [
            const SizedBox(height: 100),
            Center(child: Text(s.isZh ? '内容加载失败，请下拉重试' : 'Could not load posts. Pull to retry.')),
          ]);
        }
        final posts = snapshot.data ?? [];
        if (posts.isEmpty) {
          return ListView(children: [
            const SizedBox(height: 100),
            Center(child: Text(s.isZh ? '暂时没有公开内容' : 'No public posts yet')),
          ]);
        }
        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: posts.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) => _PostCard(post: posts[index], isZh: s.isZh),
        );
      },
    );
  }

  Widget _buildProducts(AppStrings s) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _products,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const ListView(children: [SizedBox(height: 180), Center(child: CircularProgressIndicator())]);
        }
        if (snapshot.hasError) {
          return ListView(children: [
            const SizedBox(height: 100),
            Center(child: Text(s.isZh ? '商品加载失败，请下拉重试' : 'Could not load products. Pull to retry.')),
          ]);
        }
        final products = snapshot.data ?? [];
        if (products.isEmpty) {
          return ListView(children: [
            const SizedBox(height: 100),
            Center(child: Text(s.isZh ? '暂无在售商品' : 'No products available yet')),
          ]);
        }
        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: products.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) => _ProductCard(product: products[index]),
        );
      },
    );
  }
}

class _PostCard extends StatelessWidget {
  const _PostCard({required this.post, required this.isZh});
  final Map<String, dynamic> post;
  final bool isZh;

  @override
  Widget build(BuildContext context) {
    final title = (post['title'] as String?)?.trim() ?? '';
    final description = (post['description'] as String?)?.trim() ?? '';
    final type = post['content_type'] as String? ?? 'post';
    final typeLabel = switch (type) {
      'short_video' => isZh ? '短视频' : 'Short video',
      'video' => isZh ? '视频' : 'Video',
      'live' => isZh ? '直播' : 'Live',
      'image_text' => isZh ? '图文' : 'Image & text',
      'collection' => isZh ? '合集' : 'Collection',
      'product' => isZh ? '商品' : 'Product',
      _ => isZh ? '动态' : 'Post',
    };
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(typeLabel, style: Theme.of(context).textTheme.labelMedium),
            if (title.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
            ],
            if (description.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(description, maxLines: 5, overflow: TextOverflow.ellipsis),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.favorite_border, size: 16),
                const SizedBox(width: 4),
                Text('${post['like_count'] ?? 0}'),
                const SizedBox(width: 16),
                const Icon(Icons.mode_comment_outlined, size: 16),
                const SizedBox(width: 4),
                Text('${post['comment_count'] ?? 0}'),
                const Spacer(),
                Text(
                  (post['created_at'] as String?)?.substring(0, 10) ?? '',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product});
  final Map<String, dynamic> product;

  @override
  Widget build(BuildContext context) {
    final price = product['price'];
    final currency = (product['currency'] as String?)?.trim() ?? '';
    return Card(
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.shopping_bag_outlined)),
        title: Text(product['title'] as String? ?? ''),
        subtitle: Text(product['description'] as String? ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Text('$currency $price', style: Theme.of(context).textTheme.titleSmall),
      ),
    );
  }
}
