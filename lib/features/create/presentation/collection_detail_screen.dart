import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../data/post_collection_repository.dart';

class CollectionDetailScreen extends StatefulWidget {
  const CollectionDetailScreen({super.key, required this.collectionId});
  final String collectionId;

  @override
  State<CollectionDetailScreen> createState() => _CollectionDetailScreenState();
}

class _CollectionDetailScreenState extends State<CollectionDetailScreen> {
  late Future<PostCollection> _future;

  @override
  void initState() {
    super.initState();
    _future = PostCollectionRepository().fetch(widget.collectionId);
  }

  @override
  Widget build(BuildContext context) {
    final zh = AppStrings.of(context).isZh;
    return Scaffold(
      appBar: AppBar(title: Text(zh ? '合集' : 'Collection')),
      body: FutureBuilder<PostCollection>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError || !snapshot.hasData) return Center(child: Text(zh ? '合集暂时无法打开。' : 'Could not open this collection.'));
          final collection = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(collection.title, style: Theme.of(context).textTheme.headlineSmall),
              if (collection.description?.trim().isNotEmpty == true) ...[
                const SizedBox(height: 8),
                Text(collection.description!),
              ],
              const SizedBox(height: 8),
              Text('${collection.items.length} ${zh ? '件作品' : 'posts'} · ${collection.collectionType == 'videos' ? (zh ? '视频合集' : 'Video series') : (zh ? '作品集' : 'Works collection')}'),
              const Divider(height: 28),
              for (var index = 0; index < collection.items.length; index++)
                ListTile(
                  leading: CircleAvatar(child: Text('${index + 1}')),
                  title: Text(collection.items[index].title.trim().isEmpty ? (zh ? '无标题作品' : 'Untitled post') : collection.items[index].title),
                  subtitle: Text(_typeLabel(collection.items[index].contentType, zh)),
                ),
            ],
          );
        },
      ),
    );
  }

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
