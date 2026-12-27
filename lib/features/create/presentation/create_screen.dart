import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart' show XTypeGroup, openFile;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:video_player/video_player.dart';
import 'package:video_thumbnail_gdx_plus/video_thumbnail_gdx_plus.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/auth/auth_session_aware_state.dart';
import '../../../core/config/app_config.dart';
import '../../../core/l10n/app_strings.dart';
import '../data/media_upload_policy.dart';
import '../data/create_draft_repository.dart';
import 'create_collection_screen.dart';
import '../../../shared/models/content_category.dart';
import '../../../app/tab_refresh_controller.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../../nearby/data/nearby_location_service.dart';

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
        label: strings.isZh ? '动态' : 'Dynamic',
        icon: Icons.dynamic_feed_outlined,
        isDynamic: true,
      ),
      _CreateOption(
        label: strings.isZh ? '作品集 / 视频合集' : 'Collections',
        icon: Icons.collections_outlined,
        isCollection: true,
      ),
      _CreateOption(
        label: strings.isZh ? '音频' : 'Audio',
        icon: Icons.headphones_outlined,
        contentType: 'audio',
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
    if (option.isCollection) {
      final signedIn = await requireSignIn(context, reason: 'create');
      if (!signedIn || !context.mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const CreateCollectionScreen()),
      );
      return;
    }
    if (option.isDynamic) {
      final format = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (sheetContext) {
          final isZh = strings.isZh;
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.edit_note),
                  title: Text(isZh ? '文字' : 'Text'),
                  onTap: () => Navigator.pop(sheetContext, 'text'),
                ),
                ListTile(
                  leading: const Icon(Icons.image_outlined),
                  title: Text(isZh ? '图片' : 'Photo'),
                  onTap: () => Navigator.pop(sheetContext, 'image'),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: Text(isZh ? '图文' : 'Image & text'),
                  onTap: () => Navigator.pop(sheetContext, 'image_text'),
                ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      );
      if (format == null || !context.mounted) return;
      final signedIn = await requireSignIn(context, reason: 'create');
      if (!signedIn || !context.mounted) return;
      final imageOnly = format == 'image';
      final contentType = format == 'text' ? 'text' : 'image_text';
      final published = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => _CreatePostEditor(
            contentType: contentType,
            imageOnly: imageOnly,
          ),
        ),
      );
      if (published == true && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(strings.isZh ? '发布成功' : 'Published successfully'),
          ),
        );
      }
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
    this.isCollection = false,
    this.isDynamic = false,
  });

  final String label;
  final IconData icon;
  final String? contentType;
  final bool isDrafts;
  final bool isCollection;
  final bool isDynamic;
}

class _CreatePostEditor extends StatefulWidget {
  const _CreatePostEditor({
    required this.contentType,
    this.draft,
    this.imageOnly = false,
  });

  final String contentType;
  final PostDraft? draft;
  final bool imageOnly;

  @override
  State<_CreatePostEditor> createState() => _CreatePostEditorState();
}

class _CreatePostEditorState extends State<_CreatePostEditor>
    with AuthSessionAwareState<_CreatePostEditor> {
  late final AuthSessionSnapshot _ownerSession;
  bool _sessionInvalidated = false;
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();
  final _picker = ImagePicker();

  XFile? _media;
  VideoPlayerController? _videoPreviewController;
  List<XFile> _images = [];
  List<PostDraftMedia> _draftMediaItems = [];
  String? _draftId;
  String? _draftMediaPath;
  String? _draftMediaMimeType;
  int? _draftMediaSizeBytes;
  String _visibility = 'public';
  String? _category;
  bool _draftHadCategory = false;
  bool _shareApproximateLocation = false;
  NearbyCoordinates? _approximateLocation;
  bool _busy = false;
  String? _error;

  bool get _needsVideo =>
      widget.contentType == 'short_video' || widget.contentType == 'video';

  bool get _needsAudio => widget.contentType == 'audio';

  bool get _hasValidOwnerSession =>
      !_sessionInvalidated && isCurrentAuthSession(_ownerSession);

  bool _ensureOwnerSession() {
    if (_hasValidOwnerSession) return true;
    if (mounted) {
      setState(() {
        _sessionInvalidated = true;
        _busy = false;
        _error = AppStrings.of(context).isZh
            ? '账号已切换，请关闭此编辑页后重新创建内容。'
            : 'The account changed. Close this editor and start a new post.';
      });
    }
    return false;
  }

  void _throwIfOwnerSessionChanged() {
    if (!_hasValidOwnerSession) {
      throw StateError('CREATE_SESSION_CHANGED');
    }
  }

  @override
  void initState() {
    super.initState();
    _ownerSession = AuthService.instance.sessionSnapshot;
    final draft = widget.draft;
    if (draft != null) {
      _draftId = draft.id;
      _titleController.text = draft.title;
      _bodyController.text = draft.description ?? '';
      _visibility = draft.visibility;
      _category = draft.category;
      _draftHadCategory = draft.category != null;
      _draftMediaPath = draft.mediaObjectPath;
      _draftMediaMimeType = draft.mediaMimeType;
      _draftMediaSizeBytes = draft.mediaSizeBytes;
      _draftMediaItems = List.of(draft.mediaItems);
    }
  }

  @override
  void onAuthSessionChanged(AuthSessionChange change) {
    _sessionInvalidated = true;
    _titleController.clear();
    _bodyController.clear();
    _media = null;
    _disposeVideoPreview();
    _images.clear();
    _draftMediaItems.clear();
    _draftId = null;
    _draftMediaPath = null;
    _draftMediaMimeType = null;
    _draftMediaSizeBytes = null;
    _category = null;
    _draftHadCategory = false;
    _visibility = 'public';
    _approximateLocation = null;
    _shareApproximateLocation = false;
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = AppStrings.of(context).isZh
          ? '账号已切换，请关闭此编辑页后重新创建内容。'
          : 'The account changed. Close this editor and start a new post.';
    });
  }

  @override
  void dispose() {
    _disposeVideoPreview();
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _pickMedia() async {
    if (!_ensureOwnerSession()) return;
    final session = _ownerSession;
    try {
      if (_needsAudio) {
        final picked = await openFile(
          acceptedTypeGroups: [
            const XTypeGroup(
              label: 'Audio',
              extensions: ['mp3', 'm4a', 'aac', 'wav'],
            ),
          ],
        );
        if (picked != null && mounted && isCurrentAuthSession(session)) {
          setState(() {
            _media = picked;
            _error = null;
          });
        }
        return;
      }
      if (widget.contentType == 'image_text') {
        final picked = await _picker.pickMultiImage(
          imageQuality: 88,
          limit: widget.imageOnly ? 1 : 10,
        );
        if (picked.isNotEmpty && mounted && isCurrentAuthSession(session)) {
          setState(() {
            _images = picked;
            _draftMediaItems = [];
            _draftMediaPath = null;
            _error = null;
          });
        }
        return;
      }
      final picked = await _picker.pickVideo(source: ImageSource.gallery);
      if (picked != null && mounted && isCurrentAuthSession(session)) {
        setState(() {
          _media = picked;
          _error = null;
        });
        unawaited(_initializeVideoPreview(picked, session));
      }
    } catch (_) {
      if (!mounted || !isCurrentAuthSession(session)) return;
      setState(() {
        _error = AppStrings.of(context).isZh
            ? '无法读取所选媒体，请检查相册权限。'
            : 'Could not access the selected media. Check gallery permissions.';
      });
    }
  }

  Future<void> _initializeVideoPreview(
    XFile media,
    AuthSessionSnapshot session,
  ) async {
    _disposeVideoPreview();
    final controller = VideoPlayerController.file(File(media.path));
    try {
      await controller.initialize();
      await controller.setLooping(true);
      if (!mounted ||
          !isCurrentAuthSession(session) ||
          _media?.path != media.path) {
        await controller.dispose();
        return;
      }
      setState(() => _videoPreviewController = controller);
    } catch (_) {
      await controller.dispose();
      if (mounted &&
          isCurrentAuthSession(session) &&
          _media?.path == media.path) {
        setState(() => _videoPreviewController = null);
      }
    }
  }

  void _disposeVideoPreview() {
    final controller = _videoPreviewController;
    _videoPreviewController = null;
    if (controller != null) unawaited(controller.dispose());
  }

  Future<void> _toggleVideoPreview() async {
    final controller = _videoPreviewController;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      await controller.play();
    }
    if (mounted && identical(_videoPreviewController, controller)) {
      setState(() {});
    }
  }

  String? _imageMimeType(XFile image) {
    const types = {
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'webp': 'image/webp',
      'heic': 'image/heic',
    };
    final extension = image.name.contains('.')
        ? image.name.split('.').last.toLowerCase()
        : '';
    final mime = types[extension];
    final declared = image.mimeType?.split(';').first.trim().toLowerCase();
    if (mime == null ||
        (declared != null &&
            declared.isNotEmpty &&
            declared != 'application/octet-stream' &&
            declared != mime &&
            !(declared == 'image/jpg' && mime == 'image/jpeg'))) {
      return null;
    }
    return mime;
  }

  void _normalizeDraftMediaItems() {
    _draftMediaItems = List.generate(
      _draftMediaItems.length,
      (index) {
        final item = _draftMediaItems[index];
        return PostDraftMedia(
          objectPath: item.objectPath,
          mimeType: item.mimeType,
          fileSizeBytes: item.fileSizeBytes,
          sortOrder: index,
          isPrimary: index == 0,
          uploadState: item.uploadState,
        );
      },
    );
    final primary = _draftMediaItems.isEmpty ? null : _draftMediaItems.first;
    _draftMediaPath = primary?.objectPath;
    _draftMediaMimeType = primary?.mimeType;
    _draftMediaSizeBytes = primary?.fileSizeBytes;
  }

  void _moveDraftMedia(int index, int direction) {
    final next = index + direction;
    if (next < 0 || next >= _draftMediaItems.length) return;
    setState(() {
      final item = _draftMediaItems.removeAt(index);
      _draftMediaItems.insert(next, item);
      _normalizeDraftMediaItems();
    });
  }

  void _removeDraftMedia(int index) {
    setState(() {
      _draftMediaItems.removeAt(index);
      _normalizeDraftMediaItems();
    });
  }

  void _moveImage(int index, int direction) {
    final next = index + direction;
    if (next < 0 || next >= _images.length) return;
    setState(() {
      final item = _images.removeAt(index);
      _images.insert(next, item);
    });
  }

  void _removeImage(int index) {
    setState(() => _images.removeAt(index));
  }

  Future<void> _setShareApproximateLocation(bool enabled) async {
    if (!_ensureOwnerSession()) return;
    final session = _ownerSession;
    if (!enabled) {
      setState(() {
        _shareApproximateLocation = false;
        _approximateLocation = null;
      });
      return;
    }
    final result = await const NearbyLocationService().requestApproximateLocation();
    if (!mounted || !isCurrentAuthSession(session)) return;
    if (result.coordinates == null) {
      setState(() {
        _shareApproximateLocation = false;
        _approximateLocation = null;
        _error = AppStrings.of(context).isZh
            ? '无法获取大致位置，未分享任何位置。'
            : 'Approximate location is unavailable. Nothing was shared.';
      });
      return;
    }
    setState(() {
      _shareApproximateLocation = true;
      _approximateLocation = result.coordinates;
      _error = null;
    });
  }

  Future<void> _publish() async {
    if (!_ensureOwnerSession()) return;
    final ownerSession = _ownerSession;
    final strings = AppStrings.of(context);
    final title = _titleController.text.trim();
    final body = _bodyController.text.trim();
    final hasSelectedImage = _images.isNotEmpty ||
        _draftMediaItems.isNotEmpty ||
        _draftMediaPath != null;
    if (title.isEmpty && body.isEmpty &&
        !(widget.imageOnly && hasSelectedImage)) {
      setState(() => _error = strings.isZh
          ? '请填写标题或正文。'
          : 'Add a title or some text before publishing.');
      return;
    }
    final hasInterruptedDraftMedia = _media == null &&
        _images.isEmpty &&
        _draftMediaItems.any((item) => !item.isUploaded);
    if (hasInterruptedDraftMedia) {
      setState(() => _error = strings.isZh
          ? '草稿中的媒体上传未完成，请重新选择文件后再发布或保存。'
          : 'This draft has an interrupted media upload. Select the file again before saving or publishing.');
      return;
    }
    final hasImageTextMedia = _images.isNotEmpty || _draftMediaItems.isNotEmpty || _draftMediaPath != null;
    if (widget.contentType != 'text' &&
        (widget.contentType == 'image_text'
            ? !hasImageTextMedia
            : _media == null && _draftMediaPath == null)) {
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

    final currentUser = AuthService.instance.currentUser;
    if (currentUser == null || currentUser.id != ownerSession.userId) return;

    final mediaMimeType = _media == null
        ? null
        : MediaUploadPolicy.mimeTypeFor(
            fileName: _media!.name,
            declaredMimeType: _media!.mimeType,
            isVideo: _needsVideo,
            isAudio: _needsAudio,
          );
    if (_media != null && mediaMimeType == null) {
      setState(() {
        _error = strings.isZh
            ? '暂不支持该媒体格式，请选择 JPG、PNG、WebP、HEIC、MP4、MOV、M4V、WebM、MKV 或 MP3、M4A、AAC、WAV 文件。'
            : 'Unsupported format. Choose JPG, PNG, WebP, HEIC, MP4, MOV, M4V, WebM, MKV, MP3, M4A, AAC or WAV.';
      });
      return;
    }
    int? mediaFileSize;
    try {
      if (_media != null) {
        mediaFileSize = await File(_media!.path).length();
      }
    } catch (_) {
      if (!mounted || !isCurrentAuthSession(ownerSession)) return;
      setState(() {
        _error = strings.isZh
            ? '无法读取所选文件，请重新选择。'
            : 'Could not read the selected file. Choose it again.';
      });
      return;
    }
    if (!mounted || !isCurrentAuthSession(ownerSession)) return;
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

    // Stage newly selected media through the durable draft pipeline first.
    // If the process exits during or after Storage transfer, the draft retains
    // pending/uploaded state and can be resumed instead of leaving an orphan.
    if (_media != null || _images.isNotEmpty) {
      try {
        final durableDraftId = await CreateDraftRepository().save(
          id: _draftId,
          contentType: widget.contentType,
          title: title,
          description: body,
          visibility: _visibility,
          category: _category,
          includeNullCategory: _draftHadCategory,
          media: _media,
          images: _images,
          existingMediaItems: _draftMediaItems,
          existingMediaPath: _draftMediaItems.any((item) => !item.isUploaded)
              ? null
              : _draftMediaPath,
          existingMediaMimeType: _draftMediaMimeType,
          existingMediaSizeBytes: _draftMediaSizeBytes,
          expectedSession: ownerSession,
          mimeType: mediaMimeType ?? _draftMediaMimeType ?? '',
          mediaSizeBytes: mediaFileSize ?? _draftMediaSizeBytes,
        );
        _throwIfOwnerSessionChanged();
        final savedDraft = (await CreateDraftRepository().fetchDrafts())
            .firstWhere((draft) => draft.id == durableDraftId);
        _throwIfOwnerSessionChanged();
        _draftId = durableDraftId;
        _draftMediaItems = List<PostDraftMedia>.from(savedDraft.mediaItems);
        _draftMediaPath = savedDraft.mediaObjectPath;
        _draftMediaMimeType = savedDraft.mediaMimeType;
        _draftMediaSizeBytes = savedDraft.mediaSizeBytes;
        _media = null;
        _images.clear();
      } catch (_) {
        if (mounted && isCurrentAuthSession(ownerSession)) {
          setState(() {
            _busy = false;
            _error = strings.isZh
                ? '媒体已进入草稿恢复流程，但尚未完成保存。请检查草稿箱后重试发布。'
                : 'Media staging did not finish. Check Drafts and retry publishing.';
          });
        }
        return;
      }
    }

    final client = Supabase.instance.client;
    String? objectPath;
    String? thumbnailPath;
    String? postId;
    final uploadedPaths = <String>[];
    try {
      _throwIfOwnerSessionChanged();
      final mediaRecords = <Map<String, dynamic>>[];
      if (widget.contentType == 'image_text' && _images.isNotEmpty) {
        for (var index = 0; index < _images.length; index++) {
          final image = _images[index];
          final mime = _imageMimeType(image);
          final size = await File(image.path).length();
          _throwIfOwnerSessionChanged();
          if (mime == null || size <= 0 ||
              size > MediaUploadPolicy.maxFileSizeBytes) {
            throw StateError('Unsupported, empty, or oversized image.');
          }
          final extension = image.name.split('.').last.toLowerCase();
          final path = '${currentUser.id}/${const Uuid().v4()}.$extension';
          await client.storage.from('post-media').upload(
                path,
                File(image.path),
                fileOptions: FileOptions(contentType: mime, upsert: false),
              );
          uploadedPaths.add(path);
          _throwIfOwnerSessionChanged();
          objectPath ??= path;
          mediaRecords.add({
            'post_id': '',
            'owner_id': currentUser.id,
            'bucket_id': 'post-media',
            'object_path': path,
            'media_type': 'image',
            'mime_type': mime,
            'file_size_bytes': size,
            'sort_order': index,
            'is_primary': index == 0,
          });
        }
      } else if (_media != null) {
        final file = File(_media!.path);
        final extension = _media!.name.contains('.')
            ? _media!.name.split('.').last.toLowerCase()
            : 'mp4';
        objectPath = '${currentUser.id}/${const Uuid().v4()}.$extension';
        await client.storage.from('post-media').upload(
              objectPath,
              file,
              fileOptions: FileOptions(
                contentType: mediaMimeType!,
                upsert: false,
              ),
            );
        uploadedPaths.add(objectPath);
        _throwIfOwnerSessionChanged();
        mediaRecords.add({
          'post_id': '',
          'owner_id': currentUser.id,
          'bucket_id': 'post-media',
          'object_path': objectPath,
          'media_type': _needsAudio ? 'audio' : 'video',
          'mime_type': mediaMimeType,
          'file_size_bytes': mediaFileSize,
          'sort_order': 0,
          'is_primary': true,
        });
      } else if (widget.contentType == 'image_text' &&
          _draftMediaItems.isNotEmpty) {
        for (final item in _draftMediaItems) {
          mediaRecords.add({
            'post_id': '',
            'owner_id': currentUser.id,
            'bucket_id': 'post-media',
            'object_path': item.objectPath,
            'media_type': 'image',
            'mime_type': item.mimeType,
            'file_size_bytes': item.fileSizeBytes,
            'sort_order': item.sortOrder,
            'is_primary': item.isPrimary,
          });
        }
        objectPath = _draftMediaItems.firstWhere(
          (item) => item.isPrimary,
          orElse: () => _draftMediaItems.first,
        ).objectPath;
      } else {
        objectPath = _draftMediaPath;
        if (objectPath != null) {
          mediaRecords.add({
            'post_id': '',
            'owner_id': currentUser.id,
            'bucket_id': 'post-media',
            'object_path': objectPath,
            'media_type': _needsAudio ? 'audio' : (_needsVideo ? 'video' : 'image'),
            'mime_type': _draftMediaMimeType!,
            'file_size_bytes': _draftMediaSizeBytes!,
            'sort_order': 0,
            'is_primary': true,
          });
        }
      }

      // Generate a poster frame for both newly selected media and restored drafts.
      // Thumbnail generation is best-effort: a codec failure must not block publishing.
      if (_needsVideo && objectPath != null) {
        try {
          _throwIfOwnerSessionChanged();
          final thumbnailSource = _media != null
              ? _media!.path
              : await client.storage
                  .from('post-media')
                  .createSignedUrl(objectPath, 60 * 5);
          final bytes = await VideoThumbnail.thumbnailData(
            video: thumbnailSource,
            imageFormat: ImageFormat.JPEG,
            maxWidth: 640,
            timeMs: 1000,
            quality: 80,
          );
          _throwIfOwnerSessionChanged();
          if (bytes != null && bytes.isNotEmpty) {
            final path = '${currentUser.id}/${const Uuid().v4()}_thumb.jpg';
            await client.storage.from('post-media').uploadBinary(
                  path,
                  bytes,
                  fileOptions: FileOptions(
                    contentType: 'image/jpeg',
                    upsert: false,
                  ),
                );
            uploadedPaths.add(path);
            thumbnailPath = path;
            _throwIfOwnerSessionChanged();
          }
        } catch (_) {
          _throwIfOwnerSessionChanged();
          thumbnailPath = null;
        }
      }

      _throwIfOwnerSessionChanged();
      final inserted = await client
          .from('posts')
          .insert({
            'author_id': currentUser.id,
            'content_type': widget.contentType,
            'title': title,
            'description': body.isEmpty ? null : body,
            'media_url': objectPath,
            if (thumbnailPath != null) 'thumbnail_url': thumbnailPath,
            'visibility': _visibility,
            if (_category != null) 'category': _category,
          })
          .select('id')
          .single();
      postId = inserted['id'] as String;
      _throwIfOwnerSessionChanged();

      if (_shareApproximateLocation && _approximateLocation != null) {
        _throwIfOwnerSessionChanged();
        await client.from('post_locations').insert({
          'post_id': postId,
          'author_id': currentUser.id,
          'latitude': _approximateLocation!.latitude,
          'longitude': _approximateLocation!.longitude,
        });
      }

      if (mediaRecords.isNotEmpty) {
        _throwIfOwnerSessionChanged();
        await client.from('post_media').insert(
          mediaRecords.map((record) => {...record, 'post_id': postId}).toList(),
        );
      }

      _throwIfOwnerSessionChanged();
      if (_draftId != null) {
        await CreateDraftRepository().removeAfterPublish(
          _draftId!,
          keepMediaPaths: mediaRecords
              .map((record) => record['object_path'] as String)
              .toList(),
        );
      }
      if (mounted && isCurrentAuthSession(ownerSession)) {
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      // Roll back only while the publishing account is still active. A request
      // that finishes after an account switch must never clean up under the
      // newly signed-in user's credentials.
      if (isCurrentAuthSession(ownerSession)) {
        if (postId != null) {
          try {
            await client
                .from('posts')
                .delete()
                .eq('id', postId)
                .eq('author_id', ownerSession.userId!);
          } catch (_) {
            // Best-effort rollback if media metadata could not be recorded.
          }
        }
        if (uploadedPaths.isNotEmpty) {
          try {
            await client.storage.from('post-media').remove(uploadedPaths);
          } catch (_) {
            // Keep the original publish error visible.
          }
        }
      }
      if (mounted && isCurrentAuthSession(ownerSession)) {
        final categorySchemaMissing = _category != null &&
            error is PostgrestException &&
            (error.code == '42703' || error.code == 'PGRST204');
        setState(() {
          _error = categorySchemaMissing
              ? (strings.isZh
                  ? '服务器尚未启用内容分类，请暂时清除分类后发布。'
                  : 'The server has not enabled categories yet. Clear the category and publish again.')
              : (strings.isZh
                  ? '发布失败，请检查网络和媒体权限后重试。'
                  : 'Publishing failed. Check your connection and media permissions, then retry.');
        });
      }
    } finally {
      if (mounted && isCurrentAuthSession(ownerSession)) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _saveDraft() async {
    if (!_ensureOwnerSession()) return;
    final ownerSession = _ownerSession;
    final strings = AppStrings.of(context);
    final currentUser = AuthService.instance.currentUser;
    if (currentUser == null || currentUser.id != ownerSession.userId) return;
    String mime = _draftMediaMimeType ?? '';
    int? size = _draftMediaSizeBytes;
    if (_media != null) {
      mime = MediaUploadPolicy.mimeTypeFor(
            fileName: _media!.name,
            declaredMimeType: _media!.mimeType,
            isVideo: _needsVideo,
            isAudio: _needsAudio,
          ) ?? '';
      if (mime.isEmpty) {
        setState(() => _error = strings.isZh ? '不支持该媒体格式。' : 'Unsupported media format.');
        return;
      }
      try {
        size = await File(_media!.path).length();
        if (!mounted || !isCurrentAuthSession(ownerSession)) return;
      } catch (_) {
        if (!mounted || !isCurrentAuthSession(ownerSession)) return;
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
        category: _category,
        includeNullCategory: _draftHadCategory,
        media: _media,
        images: _images,
        existingMediaItems: _draftMediaItems,
        existingMediaPath: _draftMediaItems.any((item) => !item.isUploaded) ? null : _draftMediaPath,
        existingMediaMimeType: _draftMediaItems.any((item) => !item.isUploaded) ? null : _draftMediaMimeType,
        existingMediaSizeBytes: _draftMediaItems.any((item) => !item.isUploaded) ? null : _draftMediaSizeBytes,
        expectedSession: ownerSession,
        mimeType: mime,
        mediaSizeBytes: size,
      );
      if (mounted && isCurrentAuthSession(ownerSession)) Navigator.of(context).pop();
    } catch (error) {
      if (mounted && isCurrentAuthSession(ownerSession)) {
        final categorySchemaMissing = _category != null &&
            error is PostgrestException &&
            (error.code == '42703' || error.code == 'PGRST204');
        setState(() {
          _error = categorySchemaMissing
              ? (strings.isZh
                  ? '服务器尚未启用内容分类，请清除分类后再保存草稿。'
                  : 'The server has not enabled categories yet. Clear the category and save the draft again.')
              : (strings.isZh
                  ? '草稿保存失败，请稍后重试。'
                  : 'Could not save draft. Try again.');
        });
      }
    } finally {
      if (mounted && isCurrentAuthSession(ownerSession)) {
        setState(() => _busy = false);
      }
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
      case 'audio':
        return isZh ? '发布音频' : 'Publish audio';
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
            DropdownButtonFormField<String>(
              value: _category,
              decoration: InputDecoration(
                labelText: isZh ? '内容分类（选填）' : 'Category (optional)',
                border: const OutlineInputBorder(),
              ),
              hint: Text(isZh ? '选择一个分类' : 'Choose a category'),
              items: [
                DropdownMenuItem(
                  value: '',
                  child: Text(isZh ? '不分类' : 'No category'),
                ),
                ...ContentCategory.values.map((category) => DropdownMenuItem(
                      value: category.key,
                      child: Text(category.label(isZh)),
                    )),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(
                        () => _category =
                            value == null || value.isEmpty ? null : value,
                      ),
            ),
            const SizedBox(height: 12),
            if (!isText) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickMedia,
                icon: Icon(_needsAudio
                    ? Icons.audio_file_outlined
                    : _needsVideo
                        ? Icons.video_library_outlined
                        : Icons.add_photo_alternate_outlined),
                label: Text(
                  widget.contentType == 'image_text'
                      ? (isZh
                          ? (_images.isEmpty ? '从相册选择多张图片' : '重新选择图片（最多 10 张）')
                          : (_images.isEmpty ? 'Choose multiple images' : 'Replace images (up to 10)'))
                      : _needsAudio
                          ? (_media == null
                              ? (isZh ? '选择音频文件' : 'Choose an audio file')
                              : (isZh ? '更换音频文件' : 'Change audio file'))
                          : (_media == null
                              ? (isZh ? '从相册选择视频' : 'Choose a video')
                              : (isZh ? '更换视频' : 'Change video')),
                ),
              ),
              if (_media == null && _images.isEmpty &&
                  widget.contentType == 'image_text' &&
                  _draftMediaItems.isNotEmpty) ...[
                Text(isZh ? '已保存图片顺序（第一张为封面）' : 'Saved image order (first image is cover)'),
                const SizedBox(height: 8),
                for (var index = 0; index < _draftMediaItems.length; index++)
                  Card(
                    child: ListTile(
                      leading: Icon(
                        index == 0 ? Icons.image : Icons.photo_outlined,
                      ),
                      title: Text(
                        _draftMediaItems[index].objectPath.split('/').last +
                            (_draftMediaItems[index].isUploaded
                                ? ''
                                : (isZh ? '（上传中断）' : ' (upload interrupted)')),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(index == 0
                          ? (isZh ? '封面 · 已保存' : 'Cover · Saved')
                          : (isZh ? '第 ${index + 1} 张 · 已保存' : 'Image ${index + 1} · Saved')),
                      trailing: SizedBox(
                        width: 144,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            IconButton(
                              tooltip: isZh ? '上移' : 'Move up',
                              onPressed: _busy || index == 0
                                  ? null
                                  : () => _moveDraftMedia(index, -1),
                              icon: const Icon(Icons.arrow_upward),
                            ),
                            IconButton(
                              tooltip: isZh ? '下移' : 'Move down',
                              onPressed: _busy || index == _draftMediaItems.length - 1
                                  ? null
                                  : () => _moveDraftMedia(index, 1),
                              icon: const Icon(Icons.arrow_downward),
                            ),
                            IconButton(
                              tooltip: isZh ? '移除' : 'Remove',
                              onPressed: _busy ? null : () => _removeDraftMedia(index),
                              icon: const Icon(Icons.close),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ] else if (_media == null && _images.isEmpty &&
                  _draftMediaPath != null)
                ListTile(
                  leading: const Icon(Icons.check_circle_outline),
                  title: Text(isZh ? '草稿媒体已保存' : 'Draft media saved'),
                  subtitle: Text(_draftMediaMimeType ?? ''),
                ),
              if (_images.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(isZh ? '图片顺序（第一张为封面）' : 'Image order (first image is cover)'),
                const SizedBox(height: 8),
                for (var index = 0; index < _images.length; index++)
                  Card(
                    child: ListTile(
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.file(
                          File(_images[index].path),
                          width: 52,
                          height: 52,
                          fit: BoxFit.cover,
                        ),
                      ),
                      title: Text(
                        _images[index].name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(index == 0
                          ? (isZh ? '封面' : 'Cover')
                          : (isZh ? '第 ${index + 1} 张' : 'Image ${index + 1}')),
                      trailing: SizedBox(
                        width: 144,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            IconButton(
                              tooltip: isZh ? '上移' : 'Move up',
                              onPressed: _busy || index == 0
                                  ? null
                                  : () => _moveImage(index, -1),
                              icon: const Icon(Icons.arrow_upward),
                            ),
                            IconButton(
                              tooltip: isZh ? '下移' : 'Move down',
                              onPressed: _busy || index == _images.length - 1
                                  ? null
                                  : () => _moveImage(index, 1),
                              icon: const Icon(Icons.arrow_downward),
                            ),
                            IconButton(
                              tooltip: isZh ? '移除' : 'Remove',
                              onPressed: _busy ? null : () => _removeImage(index),
                              icon: const Icon(Icons.close),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
              if (_media != null) ...[
                const SizedBox(height: 10),
                if (_needsAudio)
                  ListTile(
                    leading: const Icon(Icons.audio_file_outlined, size: 32),
                    title: Text(_media!.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(isZh ? '已选择音频文件' : 'Audio file selected'),
                  )
                else if (!_needsVideo)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(
                      File(_media!.path),
                      height: 220,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  )
                else if (_videoPreviewController?.value.isInitialized == true)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AspectRatio(
                      aspectRatio: _videoPreviewController!.value.aspectRatio > 0
                          ? _videoPreviewController!.value.aspectRatio
                          : 16 / 9,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          VideoPlayer(_videoPreviewController!),
                          IconButton.filledTonal(
                            onPressed: _toggleVideoPreview,
                            icon: Icon(
                              _videoPreviewController!.value.isPlaying
                                  ? Icons.pause
                                  : Icons.play_arrow,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ListTile(
                    leading: const Icon(Icons.video_file_outlined, size: 32),
                    title: Text(_media!.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      isZh ? '已选择视频，正在准备预览…' : 'Video selected, preparing preview…',
                    ),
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
                      if (value != null) setState(() {
                        _visibility = value;
                        if (value != 'public') {
                          _shareApproximateLocation = false;
                          _approximateLocation = null;
                        }
                      });
                    },
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _shareApproximateLocation,
              onChanged: _busy || _visibility != 'public'
                  ? null
                  : _setShareApproximateLocation,
              title: Text(isZh ? '分享大致位置到附近' : 'Share approximate area to Nearby'),
              subtitle: Text(isZh
                  ? '仅公开内容可用。位置会降精度到约 1 公里范围，不显示精确坐标。'
                  : 'Public posts only. Location is coarsened to roughly a 1 km grid and exact coordinates are never shown.'),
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

class _CreateDraftsScreenState extends State<_CreateDraftsScreen>
    with AuthSessionAwareState<_CreateDraftsScreen> {
  final _repository = CreateDraftRepository();
  late final AuthSessionSnapshot _ownerSession;
  late Future<List<PostDraft>> _drafts;
  bool _sessionInvalidated = false;

  bool get _hasValidOwnerSession =>
      !_sessionInvalidated && isCurrentAuthSession(_ownerSession);

  @override
  void initState() {
    super.initState();
    _ownerSession = AuthService.instance.sessionSnapshot;
    _drafts = _repository.fetchDrafts();
  }

  @override
  void onAuthSessionChanged(AuthSessionChange change) {
    _sessionInvalidated = true;
    if (!mounted) return;
    setState(() => _drafts = Future.value(const <PostDraft>[]));
  }

  Future<void> _refresh() async {
    if (!_hasValidOwnerSession) return;
    setState(() => _drafts = _repository.fetchDrafts());
    await _drafts;
  }

  Future<void> _openDraft(PostDraft draft) async {
    if (!_hasValidOwnerSession) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _CreatePostEditor(
          contentType: draft.contentType,
          draft: draft,
        ),
      ),
    );
    if (mounted && _hasValidOwnerSession) await _refresh();
  }

  Future<void> _deleteDraft(PostDraft draft) async {
    if (!_hasValidOwnerSession) return;
    final strings = AppStrings.of(context);
    try {
      await _repository.delete(draft);
      if (mounted && _hasValidOwnerSession) await _refresh();
    } catch (_) {
      if (!mounted || !_hasValidOwnerSession) return;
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
      body: !_hasValidOwnerSession
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  isZh
                      ? '账号已切换，请关闭草稿箱后重新打开。'
                      : 'The account changed. Close Drafts and reopen it.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : FutureBuilder<List<PostDraft>>(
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
                  'audio' => isZh ? '音频' : 'Audio',
                  'text' => isZh ? '文字动态' : 'Text post',
                  _ => isZh ? '其他草稿' : 'Other draft',
                };
                return ListTile(
                  leading: Icon(draft.contentType == 'audio'
                      ? Icons.headphones_outlined
                      : draft.mediaObjectPath == null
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
