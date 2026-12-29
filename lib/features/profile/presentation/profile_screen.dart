import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../app/tab_refresh_controller.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/profile_repository.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: AuthService.instance,
    builder: (context, _) {
      final session = AuthService.instance.sessionSnapshot;
      return _ProfileBody(
        // Include the monotonic revision so A → B → A always creates a fresh
        // profile state, even when the final UID matches the original UID.
        key: ValueKey('${session.userId ?? 'guest'}:${session.revision}'),
      );
    },
  );
}

class _ProfileBody extends StatefulWidget {
  const _ProfileBody({super.key});
  @override
  State<_ProfileBody> createState() => _ProfileBodyState();
}

class _ProfileBodyState extends State<_ProfileBody> {
  final _repo = ProfileRepository();
  late Future<Map<String, dynamic>?> _profile;
  late Future<Map<String, dynamic>> _stats;
  int _worksRefreshEpoch = 0;
  bool _avatarUploading = false;
  bool _avatarRecoveryStarted = false;

  bool get _signedIn => AuthService.instance.isSignedIn;

  @override
  void initState() {
    super.initState();
    TabRefreshController.listenable(4).addListener(_handleTabReselected);
    _refresh();
  }

  @override
  void dispose() {
    TabRefreshController.listenable(4).removeListener(_handleTabReselected);
    super.dispose();
  }

  void _handleTabReselected() {
    if (!mounted) return;
    setState(() {
      _refresh();
      _worksRefreshEpoch++;
    });
  }

  Future<void> _refreshAll() async {
    if (!mounted) return;
    setState(() {
      _refresh();
      _worksRefreshEpoch++;
    });
    try {
      await Future.wait([_profile, _stats]);
    } catch (_) {
      // FutureBuilder presents the individual loading errors and retry actions.
    }
  }

  void _refresh() {
    final userId = AuthService.instance.currentUser?.id;
    if (userId != null && !_avatarRecoveryStarted) {
      _avatarRecoveryStarted = true;
      unawaited(_recoverAvatarUploads(userId));
    }
    _profile = userId != null
        ? _repo.fetchProfile(expectedUserId: userId)
        : Future.value(null);
    _stats = userId != null
        ? _repo.fetchStats(expectedUserId: userId)
        : Future.value({'likes': 0, 'following': 0, 'followers': 0, 'mutual': 0});
  }

  Future<void> _recoverAvatarUploads(String userId) async {
    try {
      await _repo.recoverPendingAvatarUploads(expectedUserId: userId);
    } catch (_) {
      // A transient network/RLS failure must not permanently disable recovery
      // for this screen session. A later refresh can safely retry.
      if (mounted) _avatarRecoveryStarted = false;
    }
  }

  Future<void> _edit(Map<String, dynamic> profile) async {
    final editingSession = AuthService.instance.sessionSnapshot;
    final editingUserId = editingSession.userId;
    if (editingUserId == null) return;
    final zh = AppStrings.of(context).isZh;
    final name = TextEditingController(text: profile['display_name'] as String? ?? '');
    final bio = TextEditingController(text: profile['bio'] as String? ?? '');
    final result = await showDialog<List<String>>(context: context, builder: (dialogContext) => AlertDialog(
      title: Text(zh ? '编辑资料' : 'Edit profile'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, maxLength: 40, decoration: InputDecoration(labelText: zh ? '昵称' : 'Display name')),
        TextField(controller: bio, maxLength: 300, minLines: 2, maxLines: 4, decoration: InputDecoration(labelText: zh ? '个人简介' : 'Bio')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(zh ? '取消' : 'Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, [name.text, bio.text]), child: Text(zh ? '保存' : 'Save')),
      ],
    ));
    name.dispose();
    bio.dispose();
    if (result == null || !mounted) return;
    if (!AuthService.instance.isCurrentSession(editingSession)) return;
    try {
      await _repo.updateProfile(
        expectedUserId: editingUserId,
        displayName: result[0],
        bio: result[1],
      );
      if (mounted && AuthService.instance.isCurrentSession(editingSession)) {
        setState(_refresh);
      }
    } catch (_) {
      if (mounted && AuthService.instance.isCurrentSession(editingSession)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(zh ? '资料保存失败。' : 'Could not save profile.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final zh = s.isZh;
    return Scaffold(
      appBar: AppBar(actions: [
        IconButton(
          tooltip: zh ? '扫一扫' : 'Scan',
          onPressed: () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(zh ? '扫码功能正在接入。' : 'Scanner is being connected.'))),
          icon: const Icon(Icons.qr_code_scanner),
        ),
      ]),
      body: RefreshIndicator(
        onRefresh: _refreshAll,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
        FutureBuilder<Map<String, dynamic>?>(
          future: _profile,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Row(
                children: [
                  Expanded(
                    child: Text(
                      zh ? '个人资料加载失败' : 'Could not load profile',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(_refresh),
                    child: Text(zh ? '重试' : 'Retry'),
                  ),
                ],
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(),
                ),
              );
            }
            final profile = snapshot.data ?? <String, dynamic>{};
            final displayName = (profile['display_name'] as String?)?.trim();
            final username = profile['username'] as String? ?? '';
            final avatar = profile['avatar_url'] as String?;
            return Row(children: [
              _avatarButton(avatar, zh),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_signedIn ? (displayName?.isNotEmpty == true ? displayName! : (username.isEmpty ? 'LikeDo user' : username)) : s.guest, style: Theme.of(context).textTheme.titleLarge),
                if (_signedIn && username.isNotEmpty) Text('@$username'),
                if (!_signedIn) Text(zh ? '登录后完善个人资料' : 'Sign in to complete your profile'),
                if ((profile['bio'] as String?)?.isNotEmpty == true) Text(profile['bio'] as String, maxLines: 2, overflow: TextOverflow.ellipsis),
              ])),
              OutlinedButton(
                onPressed: _signedIn
                    ? (snapshot.hasData ? () => _edit(profile) : null)
                    : () => requireSignIn(context, reason: 'profile'),
                child: Text(_signedIn ? (zh ? '编辑资料' : 'Edit') : s.login),
              ),
            ]);
          },
        ),
        const SizedBox(height: 24),
        FutureBuilder<Map<String, dynamic>>(
          future: _stats,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      zh ? '社交数据加载失败' : 'Could not load social stats',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(_refresh),
                    child: Text(zh ? '重试' : 'Retry'),
                  ),
                ],
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: CircularProgressIndicator(),
                ),
              );
            }
            final data = snapshot.data ?? {'likes': 0, 'following': 0, 'followers': 0, 'mutual': 0};
            final items = [
              (zh ? '获赞' : 'Likes', data['likes'] ?? 0),
              (zh ? '关注' : 'Following', data['following'] ?? 0),
              (zh ? '粉丝' : 'Followers', data['followers'] ?? 0),
              (zh ? '互关' : 'Mutual', data['mutual'] ?? 0),
            ];
            return Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: items.map((item) => Column(children: [
              Text('${item.$2}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              Text(item.$1, style: Theme.of(context).textTheme.bodySmall),
            ])).toList());
          },
        ),
        const SizedBox(height: 24),
        _shortcuts(zh),
        const SizedBox(height: 18),
        _MyWorksSection(
          signedIn: _signedIn,
          userId: AuthService.instance.currentUser?.id,
          refreshEpoch: _worksRefreshEpoch,
        ),
        if (_signedIn) ...[
          const SizedBox(height: 12),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: Text(zh ? '退出登录' : 'Log out'),
            onTap: () async {
              final logoutSession = AuthService.instance.sessionSnapshot;
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: Text(zh ? '退出登录' : 'Log out'),
                  content: Text(
                    zh ? '确定要退出当前账号吗？' : 'Are you sure you want to log out?',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: Text(zh ? '取消' : 'Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                      child: Text(zh ? '退出登录' : 'Log out'),
                    ),
                  ],
                ),
              );
              if (confirmed != true || !mounted) return;
              // A confirmation opened for one session must never sign out a
              // different session after an account switch.
              if (!AuthService.instance.isCurrentSession(logoutSession)) return;
              try {
                await AuthService.instance.signOut();
              } catch (_) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        zh ? '退出登录失败，请重试。' : 'Could not log out. Please try again.',
                      ),
                    ),
                  );
                }
              }
            },
          ),
        ],
          ],
        ),
      ),
    );
  }

  Widget _avatarButton(String? avatar, bool zh) {
    return Tooltip(
      message: zh ? '更换头像' : 'Change avatar',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: _avatarUploading
            ? null
            : () {
                if (!_signedIn) {
                  requireSignIn(context, reason: 'profile');
                } else {
                  _changeAvatar();
                }
              },
        child: Stack(
          children: [
            CircleAvatar(
              radius: 34,
              backgroundImage:
                  avatar == null || avatar.isEmpty ? null : NetworkImage(avatar),
              child: avatar == null || avatar.isEmpty
                  ? const Icon(Icons.person_outline, size: 36)
                  : null,
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: CircleAvatar(
                radius: 12,
                backgroundColor: Theme.of(context).colorScheme.primary,
                child: _avatarUploading
                    ? const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.edit, size: 13, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _changeAvatar() async {
    if (_avatarUploading) return;
    final uploadSession = AuthService.instance.sessionSnapshot;
    final userId = uploadSession.userId;
    if (userId == null) {
      requireSignIn(context, reason: 'profile');
      return;
    }
    setState(() => _avatarUploading = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      if (!AuthService.instance.isCurrentSession(uploadSession)) return;

      final extension = picked.path.contains('.')
          ? picked.path.split('.').last.toLowerCase()
          : '';
      const contentTypes = <String, String>{
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'png': 'image/png',
        'webp': 'image/webp',
        'heic': 'image/heic',
      };
      final contentType = contentTypes[extension];
      if (contentType == null) {
        throw StateError(zhSafeFormatMessage());
      }
      final bytes = await picked.readAsBytes();
      if (!mounted || !AuthService.instance.isCurrentSession(uploadSession)) return;
      await _repo.uploadAvatar(
        expectedUserId: userId,
        bytes: bytes,
        extension: extension,
        contentType: contentType,
      );
      if (!mounted || !AuthService.instance.isCurrentSession(uploadSession)) return;
      setState(_refresh);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(
          AppStrings.of(context).isZh ? '头像已更新' : 'Profile photo updated',
        )),
      );
    } catch (_) {
      if (!mounted || !AuthService.instance.isCurrentSession(uploadSession)) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(
          AppStrings.of(context).isZh
              ? '头像上传失败，请检查图片格式和网络后重试。'
              : 'Could not upload the image. Check its format and connection, then retry.',
        )),
      );
    } finally {
      if (mounted) setState(() => _avatarUploading = false);
    }
  }

  String zhSafeFormatMessage() => AppStrings.of(context).isZh
      ? '仅支持 JPG、PNG、WebP 或 HEIC 图片。'
      : 'Choose a JPG, PNG, WebP, or HEIC image.';

  Widget _shortcuts(bool zh) {
    final labels = zh
        ? ['订单', '钱包', '浏览记录', '下载', '客服', '隐私设置', '设置', '全部功能']
        : ['Orders', 'Wallet', 'History', 'Downloads', 'Support', 'Privacy', 'Settings', 'All features'];
    const icons = [Icons.receipt_long, Icons.account_balance_wallet_outlined, Icons.history, Icons.download_outlined, Icons.support_agent, Icons.lock_outline, Icons.settings_outlined, Icons.apps];
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: labels.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, childAspectRatio: 1.05),
      itemBuilder: (_, index) => InkWell(
        onTap: () {
          // Language preferences are available to guests as well. Only
          // account-specific destinations should require authentication.
          if (index == 7) {
            context.push('/features');
          } else if (index == 6) {
            context.push('/settings');
          } else if (!_signedIn) {
            requireSignIn(context, reason: 'profile');
          } else if (index == 0) {
            context.push('/orders');
          } else if (index == 2) {
            context.push('/history');
          } else {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(zh ? '${labels[index]}功能正在接入。' : '${labels[index]} is being connected.')));
          }
        },
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icons[index], size: 25),
          const SizedBox(height: 6),
          Text(labels[index], style: const TextStyle(fontSize: 12)),
        ]),
      ),
    );
  }
}

class _MyWorksSection extends StatefulWidget {
  const _MyWorksSection({
    required this.signedIn,
    required this.userId,
    required this.refreshEpoch,
  });

  final bool signedIn;
  final String? userId;
  final int refreshEpoch;

  @override
  State<_MyWorksSection> createState() => _MyWorksSectionState();
}

class _MyWorksSectionState extends State<_MyWorksSection> {
  ProfilePostCategory _selected = ProfilePostCategory.works;

  @override
  Widget build(BuildContext context) {
    final zh = AppStrings.of(context).isZh;
    final filters = <(ProfilePostCategory, String)>[
      (ProfilePostCategory.works, zh ? '作品' : 'Works'),
      (ProfilePostCategory.private, zh ? '私密' : 'Private'),
      (ProfilePostCategory.liked, zh ? '喜欢' : 'Liked'),
      (ProfilePostCategory.saved, zh ? '收藏' : 'Saved'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final filter in filters)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(filter.$2),
                    selected: _selected == filter.$1,
                    onSelected: (_) => setState(() => _selected = filter.$1),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 260,
          child: _ProfilePostsTab(
            key: ValueKey(
              'my-works-${_selected.name}-${widget.signedIn}-${widget.refreshEpoch}',
            ),
            category: _selected,
            signedIn: widget.signedIn,
            expectedUserId: widget.userId,
          ),
        ),
      ],
    );
  }
}

class _ProfilePostsTab extends StatefulWidget {
  const _ProfilePostsTab({
    super.key,
    required this.category,
    required this.signedIn,
    required this.expectedUserId,
  });
  final ProfilePostCategory category;
  final bool signedIn;
  final String? expectedUserId;
  @override
  State<_ProfilePostsTab> createState() => _ProfilePostsTabState();
}

class _ProfilePostsTabState extends State<_ProfilePostsTab> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _loadPosts();
  }

  Future<List<Map<String, dynamic>>> _loadPosts() {
    final userId = widget.expectedUserId;
    return widget.signedIn && userId != null
        ? ProfileRepository().fetchPosts(
            widget.category,
            expectedUserId: userId,
          )
        : Future.value([]);
  }

  void _retry() {
    setState(() => _future = _loadPosts());
  }

  @override
  Widget build(BuildContext context) {
    final zh = AppStrings.of(context).isZh;
    if (!widget.signedIn) return Center(child: Text(zh ? '登录后查看内容' : 'Sign in to view content'));
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(zh ? '内容加载失败' : 'Could not load content'),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _retry,
                  child: Text(zh ? '重试' : 'Retry'),
                ),
              ],
            ),
          );
        }
        final rows = snapshot.data ?? [];
        if (rows.isEmpty) return Center(child: Text(zh ? '暂无内容' : 'Nothing here yet'));
        return GridView.builder(
          padding: const EdgeInsets.only(top: 10),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 6, mainAxisSpacing: 6, childAspectRatio: .82),
          itemCount: rows.length,
          itemBuilder: (context, index) {
            final row = rows[index];
            final type = row['content_type'] as String? ?? 'post';
            final title = (row['title'] as String?)?.trim();
            final icon = type == 'short_video' || type == 'video' ? Icons.play_circle_outline : type == 'live' ? Icons.live_tv : Icons.article_outlined;
            return InkWell(
              onTap: () => context.push(type == 'collection' ? '/collections/${row['id']}' : '/posts/${row['id']}'),
              child: Container(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if ((row['thumbnail_url'] as String?)?.isNotEmpty == true)
                            Image.network(
                              row['thumbnail_url'] as String,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Center(
                                child: Icon(
                                  type == 'collection' ? Icons.collections_bookmark_outlined : icon,
                                  size: 28,
                                ),
                              ),
                            )
                          else
                            Center(
                              child: Icon(
                                type == 'collection' ? Icons.collections_bookmark_outlined : icon,
                                size: 28,
                              ),
                            ),
                          if (type == 'short_video' || type == 'video')
                            const Positioned(
                              right: 6,
                              top: 6,
                              child: Icon(Icons.play_circle_fill, color: Colors.white, size: 22),
                            ),
                          if (type == 'collection')
                            const Positioned(
                              right: 6,
                              top: 6,
                              child: Icon(Icons.collections_bookmark, color: Colors.white, size: 20),
                            ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(7, 6, 7, 7),
                      child: Text(
                        title?.isNotEmpty == true ? title! : (zh ? '无标题作品' : 'Untitled post'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
