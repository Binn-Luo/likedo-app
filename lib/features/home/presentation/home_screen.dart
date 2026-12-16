import 'package:flutter/material.dart';
import '../../../core/l10n/app_strings.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _channel = 0;
  bool _showCategories = false;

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
            '摄影'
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
            'Photography'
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
                  children: List.generate(channels.length, (i) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _channel = i;
                            _showCategories = i == 0 && !_showCategories;
                          });
                        },
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              channels[i],
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: _channel == i
                                    ? FontWeight.w700
                                    : FontWeight.w400,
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
            IconButton(
              tooltip: 'Cast',
              onPressed: () {},
              icon: const Icon(Icons.cast, size: 20),
            ),
            IconButton(
              tooltip: 'Search',
              onPressed: () {},
              icon: const Icon(Icons.search, size: 21),
            ),
            IconButton(
              tooltip: 'Scan',
              onPressed: () {},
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
                itemBuilder: (_, i) {
                  return Center(
                    child: Text(
                      i == categories.length
                          ? (s.isZh ? '更多' : 'More')
                          : categories[i],
                      style: const TextStyle(fontSize: 13),
                    ),
                  );
                },
              ),
            ),
          Expanded(
            child: _channel == 5
                ? Center(
                    child: Text(
                      s.isZh
                          ? '商城首页将在商品与订单模块接入后启用'
                          : 'Marketplace will be enabled with catalog and checkout modules.',
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      _FeedPlaceholderCard(
                        title: s.isZh
                            ? '为你发现精彩内容'
                            : 'Discover something inspiring',
                        subtitle: s.isZh
                            ? '公开内容可直接浏览，无需登录。'
                            : 'Browse public content without signing in.',
                      ),
                      const SizedBox(height: 12),
                      const _FeedPlaceholderCard(
                        title: '16:9 Video',
                        subtitle: 'Long-form video card placeholder',
                      ),
                      const SizedBox(height: 12),
                      const _FeedPlaceholderCard(
                        title: 'Shorts · Image-text · Live',
                        subtitle:
                            'Mixed feed modules will be connected to repositories.',
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _FeedPlaceholderCard extends StatelessWidget {
  const _FeedPlaceholderCard({
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 150,
              decoration: BoxDecoration(
                color: Colors.black12,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Center(
                child: Icon(
                  Icons.play_circle_outline,
                  size: 42,
                  color: Colors.black45,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
