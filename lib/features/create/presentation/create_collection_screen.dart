import 'package:flutter/material.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/auth/auth_session_aware_state.dart';
import '../../../core/l10n/app_strings.dart';
import '../data/post_collection_repository.dart';

class CreateCollectionScreen extends StatefulWidget {
  const CreateCollectionScreen({super.key, this.collectionId});

  final String? collectionId;

  @override
  State<CreateCollectionScreen> createState() => _CreateCollectionScreenState();
}

class _CreateCollectionScreenState extends State<CreateCollectionScreen> with AuthSessionAwareState<CreateCollectionScreen> {
  final _repository = PostCollectionRepository();
  final _title = TextEditingController();
  final _description = TextEditingController();
  String _type = 'works';
  String _visibility = 'public';
  List<CollectionPost> _available = [];
  final List<String> _selected = [];
  String? _coverPostId;
  bool _loading = true;
  bool _initialLoad = true;
  bool _saving = false;
  String? _error;
  String? _activeUserId;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _activeUserId = AuthService.instance.currentUser?.id;
    _load();
  }

  @override
  void onAuthSessionChanged(AuthSessionChange change) {
    if (!mounted) return;
    final userId = change.currentUserId;
    if (userId == _activeUserId) return;
    _activeUserId = userId;
    _loadGeneration++;
    _title.clear();
    _description.clear();
    _selected.clear();
    _available = [];
    _coverPostId = null;
    _initialLoad = true;
    _type = 'works';
    _visibility = 'public';
    _load();
  }

  @override
  void dispose() {
    _loadGeneration++;
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final session = AuthService.instance.sessionSnapshot;
    final generation = ++_loadGeneration;
    final userId = session.userId;
    setState(() { _loading = true; _error = null; });
    try {
      final existing = widget.collectionId == null || !_initialLoad
          ? null
          : await _repository.fetch(widget.collectionId!);
      if (!mounted || generation != _loadGeneration || !AuthService.instance.isCurrentIdentity(session)) return;
      final loadType = existing?.collectionType ?? _type;
      final rows = await _repository.fetchEligiblePosts(loadType);
      if (!mounted || generation != _loadGeneration || !AuthService.instance.isCurrentIdentity(session)) return;
      setState(() {
        _available = rows;
        if (existing != null) {
          _type = existing.collectionType;
          _title.text = existing.title;
          _description.text = existing.description ?? '';
          _visibility = existing.visibility;
          _selected
            ..clear()
            ..addAll(existing.items.map((item) => item.id));
          _coverPostId = existing.coverPostId ?? (_selected.isEmpty ? null : _selected.first);
          for (final item in existing.items) {
            if (!rows.any((row) => row.id == item.id)) rows.add(item);
          }
        } else {
          _selected.removeWhere((id) => !rows.any((row) => row.id == id));
        }
        _loading = false;
        _initialLoad = false;
      });
    } catch (_) {
      if (mounted && generation == _loadGeneration && userId == AuthService.instance.currentUser?.id) {
        setState(() { _loading = false; _error = AppStrings.of(context).isZh ? '作品加载失败，请重试。' : 'Could not load your posts.'; });
      }
    }
  }

  Future<void> _changeType(String? value) async {
    if (value == null || value == _type) return;
    setState(() { _type = value; _selected.clear(); _coverPostId = null; });
    await _load();
  }

  Future<void> _save() async {
    final session = AuthService.instance.sessionSnapshot;
    final initiatingUserId = session.userId;
    if (initiatingUserId == null) return;
    final s = AppStrings.of(context);
    if (_title.text.trim().isEmpty) {
      setState(() => _error = s.isZh ? '请填写合集名称。' : 'Enter a collection title.');
      return;
    }
    if (_selected.isEmpty) {
      setState(() => _error = s.isZh ? '至少选择一件作品。' : 'Select at least one post.');
      return;
    }
    if (_selected.length > 50) {
      setState(() => _error = s.isZh ? '一个合集最多 50 件作品。' : 'A collection can contain up to 50 posts.');
      return;
    }
    final selectedPosts = _available.where((post) => _selected.contains(post.id));
    final visibilityConflict = selectedPosts.any((post) =>
        _visibility == 'public'
            ? post.visibility != 'public'
            : _visibility == 'followers' && post.visibility == 'private');
    if (visibilityConflict) {
      setState(() => _error = s.isZh
          ? '合集中的作品可见范围不能比合集本身更严格。请调整作品或合集的可见范围。'
          : 'An item cannot be more restricted than its collection. Adjust the item or collection visibility.');
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      final id = await _repository.save(
        title: _title.text,
        description: _description.text,
        visibility: _visibility,
        collectionType: _type,
        itemIds: List<String>.of(_selected),
        collectionId: widget.collectionId,
        coverPostId: _coverPostId ?? _selected.first,
      );
      if (mounted && AuthService.instance.isCurrentSession(session)) Navigator.of(context).pop(id);
    } catch (_) {
      if (mounted && AuthService.instance.isCurrentSession(session)) setState(() => _error = s.isZh ? '合集保存失败，请检查作品状态后重试。' : 'Could not save the collection. Check the selected posts and try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = AppStrings.of(context).isZh;
    return Scaffold(
      appBar: AppBar(title: Text(widget.collectionId == null ? (zh ? '创建作品集' : 'Create collection') : (zh ? '编辑合集' : 'Edit collection'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'works', label: Text(zh ? '作品集' : 'Works'), icon: const Icon(Icons.collections_outlined)),
                    ButtonSegment(value: 'videos', label: Text(zh ? '视频合集' : 'Video series'), icon: const Icon(Icons.video_library_outlined)),
                  ],
                  selected: {_type},
                  onSelectionChanged: _saving ? null : (value) => _changeType(value.first),
                ),
                const SizedBox(height: 16),
                TextField(controller: _title, maxLength: 80, decoration: InputDecoration(labelText: zh ? '合集名称' : 'Collection title', border: const OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: _description, maxLength: 500, minLines: 2, maxLines: 4, decoration: InputDecoration(labelText: zh ? '简介（可选）' : 'Description (optional)', border: const OutlineInputBorder())),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _visibility,
                  decoration: InputDecoration(labelText: zh ? '谁可以看' : 'Who can view'),
                  items: [
                    DropdownMenuItem(value: 'public', child: Text(zh ? '公开' : 'Public')),
                    DropdownMenuItem(value: 'followers', child: Text(zh ? '仅关注者' : 'Followers')),
                    DropdownMenuItem(value: 'private', child: Text(zh ? '仅自己' : 'Only me')),
                  ],
                  onChanged: _saving ? null : (value) { if (value != null) setState(() => _visibility = value); },
                ),
                const SizedBox(height: 18),
                Row(children: [
                  Expanded(child: Text(zh ? '选择作品' : 'Select posts', style: Theme.of(context).textTheme.titleMedium)),
                  Text('${_selected.length}/50'),
                ]),
                const SizedBox(height: 8),
                if (_selected.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(zh ? '封面作品' : 'Cover post', style: Theme.of(context).textTheme.titleSmall),
                  DropdownButtonFormField<String>(
                    value: _coverPostId ?? _selected.first,
                    items: [
                      for (final id in _selected)
                        DropdownMenuItem(
                          value: id,
                          child: Text(
                            _available.firstWhere((item) => item.id == id).title.trim().isEmpty
                                ? (zh ? '无标题作品' : 'Untitled post')
                                : _available.firstWhere((item) => item.id == id).title,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _saving ? null : (value) => setState(() => _coverPostId = value),
                  ),

                  const SizedBox(height: 10),
                  Text(zh ? '合集顺序（可调整）' : 'Collection order (reorderable)', style: Theme.of(context).textTheme.titleSmall),
                  for (var index = 0; index < _selected.length; index++)
                    Builder(builder: (context) {
                      final id = _selected[index];
                      final post = _available.firstWhere((item) => item.id == id);
                      return ListTile(
                        dense: true,
                        leading: CircleAvatar(radius: 14, child: Text('${index + 1}')),
                        title: Text(post.title.trim().isEmpty ? (zh ? '无标题作品' : 'Untitled post') : post.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(onPressed: _saving || index == 0 ? null : () => setState(() { final item = _selected.removeAt(index); _selected.insert(index - 1, item); }), icon: const Icon(Icons.arrow_upward, size: 18)),
                          IconButton(onPressed: _saving || index == _selected.length - 1 ? null : () => setState(() { final item = _selected.removeAt(index); _selected.insert(index + 1, item); }), icon: const Icon(Icons.arrow_downward, size: 18)),
                        ]),
                      );
                    }),
                ],
                if (_available.isEmpty)
                  Padding(padding: const EdgeInsets.all(24), child: Text(_type == 'videos' ? (zh ? '还没有可加入的视频作品。' : 'No videos available yet.') : (zh ? '还没有可加入的作品。' : 'No eligible posts yet.')))
                else
                  for (final post in _available)
                    CheckboxListTile(
                      value: _selected.contains(post.id),
                      onChanged: _saving || (!_selected.contains(post.id) && _selected.length >= 50)
                          ? null
                          : (checked) => setState(() {
                          if (checked == true) {
                            _selected.add(post.id);
                            _coverPostId ??= post.id;
                          } else {
                            _selected.remove(post.id);
                            if (_coverPostId == post.id) _coverPostId = _selected.isEmpty ? null : _selected.first;
                          }
                        }),
                      title: Text(post.title.trim().isEmpty ? (zh ? '无标题作品' : 'Untitled post') : post.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: Text(_typeLabel(post.contentType, zh)),
                      secondary: Icon(_typeIcon(post.contentType)),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _saving || _available.isEmpty ? null : _save,
                  child: _saving ? const CircularProgressIndicator() : Text(widget.collectionId == null ? (zh ? '保存合集' : 'Save collection') : (zh ? '保存修改' : 'Save changes')),
                ),
              ],
            ),
    );
  }

  String _typeLabel(String type, bool zh) => switch (type) {
    'short_video' => zh ? '短视频' : 'Short video',
    'video' => zh ? '长视频' : 'Video',
    'image_text' => zh ? '图文' : 'Image & text',
    'text' => zh ? '文字动态' : 'Text post',
    'live' => zh ? '直播回放' : 'Live replay',
    'product' => zh ? '商品内容' : 'Product post',
    _ => type,
  };

  IconData _typeIcon(String type) => switch (type) {
    'short_video' || 'video' => Icons.play_circle_outline,
    'image_text' => Icons.photo_library_outlined,
    'live' => Icons.live_tv_outlined,
    'product' => Icons.shopping_bag_outlined,
    _ => Icons.article_outlined,
  };
}
