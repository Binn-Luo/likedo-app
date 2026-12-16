import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    final shortcuts = s.isZh
        ? ['订单', '钱包', '浏览记录', '下载', '客服', '隐私设置', '设置', '全部功能']
        : [
            'Orders',
            'Wallet',
            'History',
            'Downloads',
            'Support',
            'Privacy',
            'Settings',
            'All features',
          ];

    final icons = [
      Icons.receipt_long,
      Icons.account_balance_wallet_outlined,
      Icons.history,
      Icons.download_outlined,
      Icons.support_agent,
      Icons.lock_outline,
      Icons.settings_outlined,
      Icons.apps,
    ];

    return StreamBuilder<User?>(
      stream: AuthService.instance.userChanges,
      builder: (context, snapshot) {
        final user = snapshot.hasData
            ? snapshot.data
            : AuthService.instance.currentUser;
        final signedIn = user != null;

        return Scaffold(
          appBar: AppBar(
            actions: [
              IconButton(
                onPressed: () {},
                icon: const Icon(Icons.qr_code_scanner),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  const CircleAvatar(
                    radius: 32,
                    child: Icon(Icons.person, size: 34),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          signedIn ? (user.email ?? 'LikeDo user') : s.guest,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          signedIn
                              ? 'LikeDo ID'
                              : (s.isZh
                                  ? '登录后完善个人资料'
                                  : 'Sign in to complete your profile'),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => requireSignIn(context, reason: 'profile'),
                    child: Text(
                      signedIn ? (s.isZh ? '编辑资料' : 'Edit') : s.login,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _Stat(label: s.isZh ? '获赞' : 'Likes'),
                  _Stat(label: s.isZh ? '关注' : 'Following'),
                  _Stat(label: s.isZh ? '粉丝' : 'Followers'),
                  _Stat(label: s.isZh ? '互关' : 'Mutual'),
                ],
              ),
              const SizedBox(height: 24),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 8,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  childAspectRatio: 1.05,
                ),
                itemBuilder: (_, i) => InkWell(
                  onTap: () {
                    if (i == 6) {
                      context.push('/settings');
                    } else {
                      requireSignIn(context, reason: 'profile');
                    }
                  },
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icons[i], size: 25),
                      const SizedBox(height: 6),
                      Text(
                        shortcuts[i],
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                s.isZh ? '我的作品' : 'My works',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              DefaultTabController(
                length: 4,
                child: Column(
                  children: [
                    TabBar(
                      tabs: [
                        Tab(text: s.isZh ? '作品' : 'Posts'),
                        Tab(text: s.isZh ? '私密' : 'Private'),
                        Tab(text: s.isZh ? '喜欢' : 'Liked'),
                        Tab(text: s.isZh ? '收藏' : 'Saved'),
                      ],
                    ),
                    SizedBox(
                      height: 130,
                      child: TabBarView(
                        children: List.generate(
                          4,
                          (_) => Center(
                            child: Text(
                              s.isZh ? '暂无内容' : 'No content yet',
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (signedIn)
                TextButton.icon(
                  onPressed: () async {
                    try {
                      await AuthService.instance.signOut();
                    } catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(error.toString())),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.logout),
                  label: Text(s.isZh ? '退出登录' : 'Log out'),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Text(
          '0',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
