import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/config/app_config.dart';
import '../../../core/l10n/app_strings.dart';
import '../data/media_upload_policy.dart';
import '../data/create_draft_repository.dart';
import '../../../app/tab_refresh_controller.dart';
import '../../../shared/widgets/auth_dialog.dart';

class CreateScreen extends StatefulWidget {
  const CreateScreen({super.key});

  @override
  State<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends State<CreateScreen> {
  @override
  void initState() {
    super.initState();
    TabRefreshController.listenable(2).addListener(_handleTabReselected);
  }

  @override
  void dispose() {
    TabRefreshController.listenable(2).removeListener(_handleTabReselected);
    super.dispose();
  }

  void _handleTabReselected() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final options = [
      _CreateOption(
        label: strings.isZh ? '短视频' : 'Short video',
        icon: Icons.video_library_outlined,
        contentType: 'short_video',
      ),
      _CreateOption(
        label: strings.isZh ? '长视频' : 'Long video',
        icon: Icons.movie_outlined,
        contentType: 'video',
      ),
      _CreateOption(
        label: strings.isZh ? '图文' : 'Image & text',
        icon: Icons.photo_library_outlined,
        contentType: 'image_text',
      ),
      _CreateOption(
        label: strings.isZh ? '文字动态' : 'Text post',
        icon: Icons.edit_note,
        contentType: 'text',
      ),
      _CreateOption(
        label: strings.isZh ? '作品集' : 'Collection',
        icon: Icons.collections_outlined,
      ),
      _CreateOption(
        label: strings.isZh ? '开启直播' : 'Go live',
        icon: Icons.wifi_tethering,
      ),
      _CreateOption(
        label: strings.isZh ? '草稿箱' : 'Drafts',
        icon: Icons.drafts_outlined,
        isDrafts: true,
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(strings.create)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final option in options)
            Card(
              child: ListTile(
                leading: Icon(option.icon),
                title: Text(option.label),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openOption(context, option),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openOption(BuildContext context, _CreateOption option) async {
    final strings = AppStrings.of(context);
    if (option.isDrafts) {
      final signedIn = await requireSignIn(context, reason: 'publish');
      if (!signedIn || !context.mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const _CreateDraftsScreen()),
      );
      return;
    }
    final contentType = option.contentType;
    if (contentType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            strings.isZh
                ? '${option.label}功能正在开发中。'
                : '${option.label} is still being developed.',
          ),
        ),
      );
      return;
    }

    final signedIn = await requireSignIn(context, reason: 'create');
    if (!signedIn || !context.mounted) return;

    final published = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _CreatePostEditor(contentType: contentType),
      ),
    );
    if (published == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(strings.isZh ? '发布成功' : 'Published successfully'),
        ),
      );
    }
  }
}

class _CreateOption {
  const _CreateOption({
    required this.label,
    required this.icon,
    this.contentType,
    this.isDrafts = false,
  });

  final String label;
  final IconData icon;
  final String? contentType;
  final bool isDrafts;
}

class _CreatePostEditor extends StatefulWidget {
  const _CreatePostEditor({required this.contentType, this.draft});

  final String contentType;
  final PostDraft? draft;

  @override
  State<_CreatePostEditor> createState() => _CreatePostEditorState();
}

class _CreatePostEditorState extends State<_CreatePostEditor> {
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();
  final _picker = ImagePicker();

  XFile? _media;
  String? _draftId;
  String? _draftMediaPath;
  String? _draftMediaMimeType;
  int? _draftMediaSizeBytes;
  String _visibility = 'public';
  bool _busy = false;
  String? _error;

  bool get _needsVideo =>
      widget.contentType == 'short_video' || widget.contentType == 'video';

  @override
  void initState() {
    super.initState();
    final draft = widget.draft;
    if (draft != null) {
      _draftId = draft.id;
      _titleController.text = draft.title;
      _bodyController.text = draft.description ?? '';
      _visibility = draft.visibility;
      _draftMediaPath = draft.mediaObjectPath;
      _draftMediaMimeType = draft.mediaMimeType;
      _draftMediaSizeBytes = draft.mediaSizeBytes;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _pickMedia() async {
    try {
      final picked = _needsVideo
          ? await _picker.pickVideo(source: ImageSource.gallery)
          : await _picker.pickImage(
              source: ImageSource.gallery,
              imageQuality: 88,
            );
      if (picked != null && mounted) {
        setState(() {
          _media = picked;
          _error = null;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = AppStrings.of(context).isZh
            ? '无法读取所选媒体，请检查相册权限。'
            : 'Could not access the selected media. Check gallery permissions.';
      });
    }
  }

  Future<void> _publish() async {
    final strings = AppStrings.of(context);
    final title = _titleController.text.trim();
    final body = _bodyController.text.trim();
    if (title.isEmpty && body.isEmpty) {
      setState(() => _error = strings.isZh
          ? '请填写标题或正文。'
          : 'Add a title or some text before publishing.');
      return;
    }
    if (widget.contentType != 'text' && _media == null && _draftMediaPath == null) {
      setState(() => _error = strings.isZh
          ? '请先选择要发布的媒体。'
          : 'Choose media before publishing.');
      return;
    }
    if (!AppConfig.supabaseConfigured) {
      setState(() => _error = strings.isZh
          ? '内容服务尚未配置。'
          : 'Publishing service is not configured.');
      return;
    }

    final user = AuthService.instance.currentUser;
    if (user == null) {
      final signedIn = await requireSignIn(context, reason: 'publish');
      if (!signedIn || !mounted) return;
    }
    final currentUser = AuthService.instance.currentUser;
    if (currentUser == null) return;

    final mediaMimeType = _media == null
        ? null
        : MediaUploadPolicy.mimeTypeFor(
            fileName: _media!.name,
            declaredMimeType: _media!.mimeType,
            isVideo: _needsVideo,
          );
    if (_media != null && mediaMimeType == null) {
      setState(() {
        _error = strings.isZh
            ? '暂不支持该媒体格式，请选择 JPG、PNG、WebP、HEIC、MP4、MOV、M4V、WebM 或 MKV 文件。'
            : 'This media format is not supported. Choose JPG, PNG, WebP, HEIC, MP4, MOV, M4V, WebM or MKV.';
      });
      return;
    }
    int? mediaFileSize;
    try {
      if (_media != null) {
        mediaFileSize = await File(_media!.path).length();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = strings.isZh
            ? '无法读取所选文件，请重新选择。'
            : 'Could not read the selected file. Choose it again.';
      });
      return;
    }
    if (!mounted) return;
    if (mediaFileSize != null && mediaFileSize <= 0) {
      setState(() {
        _error = strings.isZh
            ? '所选文件为空，请重新选择。'
            : 'The selected file is empty. Choose another file.';
      });
      return;
    }
    if (mediaFileSize != null &&
        mediaFileSize > MediaUploadPolicy.maxFileSizeBytes) {
      setState(() {
        _error = strings.isZh
            ? '文件不能超过 45 MB，请压缩后重新选择。'
            : 'Files must be 45 MB or smaller. Compress the file and try again.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final client = Supabase.instance.client;
    String? objectPath;
    String? postId;
    var uploadedThisAttempt = false;
    try {
      if (_media != null) {
        final file = File(_media!.path);
        final extension = _media!.name.contains('.')
            ? _media!.name.split('.').last.toLowerCase()
            : (_needsVideo ? 'mp4' : 'jpg');
        objectPath = '${currentUser.id}/${const Uuid().v4()}.$extension';
        await client.storage.from('post-media').upload(
              objectPath,
              file,
              fileOptions: FileOptions(
                contentType: mediaMimeType!,
                upsert: false,
              ),
            );
        uploadedThisAttempt = true;
      } else {
        objectPath = _draftMediaPath;
      }

      final inserted = await client
          .from('posts')
          .insert({
            'author_id': currentUser.id,
            'content_type': widget.contentType,
            'title': title,
            'description': body.isEmpty ? null : body,
            'media_url': objectPath,
            'visibility': _visibility,
          })
          .select('id')
          .single();
      postId = inserted['id'] as String;

      if (objectPath != null && _media != null) {
        await client.from('post_media').insert({
          'post_id': postId,
          'owner_id': currentUser.id,
          'bucket_id': 'post-media',
          'object_path': objectPath,
          'media_type': _needsVideo ? 'video' : 'image',
          'mime_type': mediaMimeType ?? _draftMediaMimeType!,
          'file_size_bytes': mediaFileSize ?? _draftMediaSizeBytes!,
          'is_primary': true,
        });
      }

      if (_draftId != null) {
        await CreateDraftRepository().removeAfterPublish(
          _draftId!,
          keepMediaPath: objectPath,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (postId != null) {
        try {
          await client.from('posts').delete().eq('id', postId);
        } catch (_) {
          // Best-effort rollback if media metadata could not be recorded.
        }
      }
      if (objectPath != null && uploadedThisAttempt) {
        try {
          await client.storage.from('post-media').remove([objectPath]);
        } catch (_) {
          // Keep the original publish error visible.
        }
      }
      if (mounted) {
        setState(() {
          _error = strings.isZh
              ? '发布失败，请检查网络和媒体权限后重试。'
              : 'Publishing failed. Check your connection and media permissions, then retry.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveDraft() async {
    final strings = AppStrings.of(context);
    final currentUser = AuthService.instance.currentUser;
    if (currentUser == null) {
      final signedIn = await requireSignIn(context, reason: 'publish');
      if (!signedIn || !mounted) return;
    }
    String mime = _draftMediaMimeType ?? '';
    int? size = _draftMediaSizeBytes;
    if (_media != null) {
      mime = MediaUploadPolicy.mimeTypeFor(
            fileName: _media!.name,
            declaredMimeType: _media!.mimeType,
            isVideo: _needsVideo,
          ) ?? '';
      if (mime.isEmpty) {
        setState(() => _error = strings.isZh ? '不支持该媒体格式。' : 'Unsupported media format.');
        return;
      }
      try {
        size = await File(_media!.path).length();
      } catch (_) {
        setState(() => _error = strings.isZh ? '无法读取媒体文件。' : 'Could not read media file.');
        return;
      }
      if (size <= 0 || size > MediaUploadPolicy.maxFileSizeBytes) {
        setState(() => _error = strings.isZh ? '文件为空或超过 45 MB。' : 'File is empty or exceeds 45 MB.');
        return;
      }
    }
    setState(() { _busy = true; _error = null; });
    try {
      await CreateDraftRepository().save(
        id: _draftId,
        contentType: widget.contentType,
        title: _titleController.text,
        description: _bodyController.text,
        visibility: _visibility,
        media: _media,
        existingMediaPath: _draftMediaPath,
        existingMediaMimeType: _draftMediaMimeType,
        existingMediaSizeBytes: _draftMediaSizeBytes,
        mimeType: mime,
        mediaSizeBytes: size,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) setState(() => _error = strings.isZh ? '草稿保存失败，请稍后重试。' : 'Could not save draft. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _title {
    final isZh = AppStrings.of(context).isZh;
    switch (widget.contentType) {
      case 'short_video':
        return isZh ? '发布短视频' : 'Publish short video';
      case 'video':
        return isZh ? '发布长视频' : 'Publish video';
      case 'image_text':
        return isZh ? '发布图文' : 'Publish image & text';
      default:
        return isZh ? '发布文字动态' : 'Publish text post';
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final isZh = strings.isZh;
    final isText = widget.contentType == 'text';

    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _titleController,
              maxLength: 120,
              decoration: InputDecoration(
                labelText: isZh ? '标题（选填）' : 'Title (optional)',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _bodyController,
              minLines: 4,
              maxLines: 10,
              maxLength: 3000,
              decoration: InputDecoration(
                labelText: isZh ? '写点内容...' : 'Write something...',
                alignLabelWithHint: true,
                border: const OutlineInputBorder(),
              ),
            ),
            if (!isText) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickMedia,
                icon: Icon(_needsVideo
                    ? Icons.video_library_outlined
                    : Icons.add_photo_alternate_outlined),
                label: Text(
                  _media == null
                      ? (isZh
                          ? (_needsVideo ? '从相册选择视频' : '从相册选择图片')
                          : (_needsVideo ? 'Choose a video' : 'Choose an image'))
                      : (isZh ? '更换媒体' : 'Change media'),
                ),
              ),
              if (_media == null && _draftMediaPath != null)
                ListTile(
                  leading: const Icon(Icons.check_circle_outline),
                  title: Text(isZh ? '草稿媒体已保存' : 'Draft media saved'),
                  subtitle: Text(_draftMediaMimeType ?? ''),
                ),
              if (_media != null) ...[
                const SizedBox(height: 10),
                if (!_needsVideo)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(
                      File(_media!.path),
                      height: 220,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  )
                else
                  ListTile(
                    leading: const Icon(Icons.video_file_outlined, size: 32),
                    title: Text(_media!.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(isZh ? '已选择视频' : 'Video selected'),
                  ),
              ],
            ],
            const SizedBox(height: 18),
            DropdownButtonFormField<String>(
              value: _visibility,
              decoration: InputDecoration(
                labelText: isZh ? '谁可以看' : 'Who can view',
                border: const OutlineInputBorder(),
              ),
              items: [
                DropdownMenuItem(
                  value: 'public',
                  child: Text(isZh ? '公开' : 'Public'),
                ),
                DropdownMenuItem(
                  value: 'followers',
                  child: Text(isZh ? '仅关注者' : 'Followers'),
                ),
                DropdownMenuItem(
                  value: 'private',
                  child: Text(isZh ? '仅自己' : 'Only me'),
                ),
              ],
              onChanged: _busy
                  ? null
                  : (value) {
                      if (value != null) setState(() => _visibility = value);
                    },
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : _saveDraft,
              icon: const Icon(Icons.save_outlined),
              label: Text(isZh ? '保存草稿' : 'Save draft'),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _busy ? null : _publish,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(isZh ? '发布' : 'Publish'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreateDraftsScreen extends StatefulWidget {
  const _CreateDraftsScreen();

  @override
  State<_CreateDraftsScreen> createState() => _CreateDraftsScreenState();
}

class _CreateDraftsScreenState extends State<_CreateDraftsScreen> {
  final _repository = CreateDraftRepository();
  late Future<List<PostDraft>> _drafts;

  @override
  void initState() {
    super.initState();
    _drafts = _repository.fetchDrafts();
  }

  Future<void> _refresh() async {
    setState(() => _drafts = _repository.fetchDrafts());
    await _drafts;
  }

  Future<void> _openDraft(PostDraft draft) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _CreatePostEditor(
          contentType: draft.contentType,
          draft: draft,
        ),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _deleteDraft(PostDraft draft) async {
    final strings = AppStrings.of(context);
    try {
      await _repository.delete(draft);
      if (mounted) await _refresh();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.isZh ? '删除草稿失败。' : 'Could not delete draft.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final isZh = strings.isZh;
    return Scaffold(
      appBar: AppBar(title: Text(isZh ? '草稿箱' : 'Drafts')),
      body: FutureBuilder<List<PostDraft>>(
        future: _drafts,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Text(isZh ? '无法加载草稿，请稍后重试。' : 'Could not load drafts. Try again.'),
            );
          }
          final drafts = snapshot.data ?? const <PostDraft>[];
          if (drafts.isEmpty) {
            return Center(child: Text(isZh ? '还没有保存的草稿' : 'No saved drafts yet'));
          }
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: drafts.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final draft = drafts[index];
                final title = draft.title.trim().isNotEmpty
                    ? draft.title.trim()
                    : (draft.description?.trim().isNotEmpty == true
                        ? draft.description!.trim()
                        : (isZh ? '未命名草稿' : 'Untitled draft'));
                final typeLabel = switch (draft.contentType) {
                  'short_video' => isZh ? '短视频' : 'Short video',
                  'video' => isZh ? '长视频' : 'Video',
                  'image_text' => isZh ? '图文' : 'Image & text',
                  _ => isZh ? '文字动态' : 'Text post',
                };
                return ListTile(
                  leading: Icon(draft.mediaObjectPath == null
                      ? Icons.edit_note_outlined
                      : Icons.perm_media_outlined),
                  title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('$typeLabel · ${draft.updatedAt.toLocal()}'),
                  onTap: () => _openDraft(draft),
                  trailing: IconButton(
                    tooltip: isZh ? '删除草稿' : 'Delete draft',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _deleteDraft(draft),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
