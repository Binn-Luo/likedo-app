import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../data/feed_post.dart';
import '../data/feed_repository.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  final _repository = FeedRepository();
  List<FeedPost> _results = [];
  bool _loading = false;
  bool _searched = false;
  String? _error;
  int _requestToken = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search([String? value]) async {
    final term = (value ?? _controller.text).trim();
    final token = ++_requestToken;
    if (term.isEmpty) {
      setState(() {
        _results = [];
        _loading = false;
        _searched = false;
        _error = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _searched = true;
      _error = null;
    });
    try {
      final results = await _repository.searchPublicPosts(term);
      if (!mounted || token != _requestToken) return;
      setState(() {
        _results = results;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || token != _requestToken) return;
      setState(() {
        _loading = false;
        _error = AppStrings.of(context).isZh
            ? '搜索暂时失败，请检查网络后重试。'
            : 'Search failed. Check your connection and try again.';
      });
    }
  }

  Future<void> _openPost(FeedPost post) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (post.mediaUrl?.isNotEmpty == true) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    post.mediaUrl!,
                    width: double.infinity,
                    height: 220,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox(
                      height: 120,
                      child: Center(child: Icon(Icons.broken_image_outlined)),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              if (post.title.isNotEmpty)
                Text(post.title, style: Theme.of(sheetContext).textTheme.titleLarge),
              if (post.description?.isNotEmpty == true) ...[
                const SizedBox(height: 8),
                Text(post.description!),
              ],
              const SizedBox(height: 12),
              Text(
                '\${post.authorName} · @\${post.username}',
                style: Theme.of(sheetContext).textTheme.bodySmall,
              ),
              Text(
                _timeLabel(post.createdAt),
                style: Theme.of(sheetContext).textTheme.labelSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _timeLabel(DateTime value) {
    final date = value.toLocal();
    return '${date.year}/${date.month}/${date.day}';
  }

  @override
  Widget build(BuildContext context) {
    final zh = AppStrings.of(context).isZh;
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          maxLength: 80,
          decoration: InputDecoration(
            hintText: zh ? '搜索公开作品' : 'Search public posts',
            border: InputBorder.none,
            counterText: '',
          ),
          onSubmitted: _search,
        ),
        actions: [
          IconButton(
            tooltip: zh ? '搜索' : 'Search',
            onPressed: _loading ? null : () => _search(),
            icon: const Icon(Icons.search),
          ),
        ],
      ),
      body: _loading && _results.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _results.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => _search(),
                        child: Text(zh ? '重试' : 'Retry'),
                      ),
                    ],
                  ),
                )
              : !_searched
                  ? Center(
                      child: Text(
                        zh ? '搜索公开作品和动态' : 'Search public posts and updates',
                      ),
                    )
                  : _results.isEmpty
                      ? Center(
                          child: Text(
                            zh ? '没有找到相关内容' : 'No matching posts found',
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: _results.length + (_loading ? 1 : 0),
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            if (index == _results.length) {
                              return const Padding(
                                padding: EdgeInsets.all(16),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              );
                            }
                            final post = _results[index];
                            return Card(
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => _openPost(post),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (post.contentType == 'video' ||
                                        post.contentType == 'short_video' ||
                                        post.mediaUrl?.isNotEmpty != true)
                                      const SizedBox(
                                        width: 104,
                                        height: 84,
                                        child: Center(
                                          child: Icon(Icons.play_circle_outline, size: 36),
                                        ),
                                      )
                                    else
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Image.network(
                                          post.mediaUrl!,
                                          width: 104,
                                          height: 84,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              const SizedBox(
                                            width: 104,
                                            height: 84,
                                            child: Icon(Icons.broken_image_outlined),
                                          ),
                                        ),
                                      )
                                    else
                                      const SizedBox(
                                        width: 104,
                                        height: 84,
                                        child: Center(
                                          child: Icon(Icons.article_outlined, size: 32),
                                        ),
                                      ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            post.title.isEmpty
                                                ? (post.description ?? '')
                                                : post.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall,
                                          ),
                                          if (post.title.isNotEmpty &&
                                              post.description?.isNotEmpty == true) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              post.description!,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                          const SizedBox(height: 6),
                                          Text(
                                            '${post.authorName} · @${post.username}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                          Text(
                                            _timeLabel(post.createdAt),
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
    );
  }
}
