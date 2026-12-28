import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';

class AllFeaturesScreen extends StatelessWidget {
  const AllFeaturesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final zh = AppStrings.of(context).isZh;
    final groups = <_FeatureGroup>[
      _FeatureGroup(
        zh ? '购物与交易' : 'Shopping',
        [
          _Feature(zh ? '商城' : 'Store', Icons.storefront_outlined, '/shop'),
          _Feature(zh ? '购物车' : 'Cart', Icons.shopping_cart_outlined, '/shop/cart', auth: true),
          _Feature(zh ? '我的订单' : 'My orders', Icons.receipt_long_outlined, '/orders', auth: true),
          _Feature(zh ? '收货地址' : 'Addresses', Icons.location_on_outlined, '/addresses', auth: true),
          _Feature(zh ? '售后服务' : 'After-sales', Icons.assignment_return_outlined, '/after-sales', auth: true),
        ],
      ),
      _FeatureGroup(
        zh ? '创作者与商家' : 'Creator & seller',
        [
          _Feature(zh ? '商家中心' : 'Seller center', Icons.store_mall_directory_outlined, '/shop/seller', auth: true),
          _Feature(zh ? '发布内容' : 'Create content', Icons.add_box_outlined, '/create', auth: true),
          _Feature(zh ? '直播工作台' : 'Live studio', Icons.live_tv_outlined, null, auth: true),
          _Feature(zh ? '创作者收益' : 'Creator earnings', Icons.query_stats_outlined, null, auth: true),
        ],
      ),
      _FeatureGroup(
        zh ? '账户与服务' : 'Account & services',
        [
          _Feature(zh ? '钱包与账单' : 'Wallet & statements', Icons.account_balance_wallet_outlined, null, auth: true),
          _Feature(zh ? '浏览记录' : 'Watch history', Icons.history, '/history', auth: true),
          _Feature(zh ? '下载管理' : 'Downloads', Icons.download_outlined, null, auth: true),
          _Feature(zh ? '客服与帮助' : 'Help & support', Icons.support_agent, null),
          _Feature(zh ? '隐私与安全' : 'Privacy & security', Icons.shield_outlined, '/privacy-security', auth: true),
          _Feature(zh ? '设置' : 'Settings', Icons.settings_outlined, '/settings'),
        ],
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(zh ? '全部功能' : 'All features')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          for (final group in groups) ...[
            Padding(
              padding: const EdgeInsets.only(top: 18, bottom: 10),
              child: Text(
                group.title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: group.items.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.08,
              ),
              itemBuilder: (context, index) {
                final item = group.items[index];
                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      if (item.requiresAuth && !AuthService.instance.isSignedIn) {
                        requireSignIn(context, reason: 'profile');
                      } else if (item.path != null) {
                        context.push(item.path!);
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              zh ? '该功能正在建设中。' : 'This feature is coming soon.',
                            ),
                          ),
                        );
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(item.icon, size: 27),
                          const SizedBox(height: 8),
                          Text(
                            item.label(zh),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                          if (item.path == null) ...[
                            const SizedBox(height: 3),
                            Text(
                              zh ? '即将开放' : 'Coming soon',
                              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _FeatureGroup {
  const _FeatureGroup(this.title, this.items);
  final String title;
  final List<_Feature> items;
}

class _Feature {
  const _Feature(this.chinese, this.icon, this.path, {this.auth = false});
  final String chinese;
  final IconData icon;
  final String? path;
  final bool auth;

  bool get requiresAuth => auth;
  String label(bool zh) => zh ? chinese : _englishLabels[chinese] ?? chinese;
}

const _englishLabels = <String, String>{
  '商城': 'Store',
  '购物车': 'Cart',
  '我的订单': 'My orders',
  '收货地址': 'Addresses',
  '售后服务': 'After-sales',
  '商家中心': 'Seller center',
  '发布内容': 'Create content',
  '直播工作台': 'Live studio',
  '创作者收益': 'Creator earnings',
  '钱包与账单': 'Wallet & statements',
  '浏览记录': 'Watch history',
  '下载管理': 'Downloads',
  '客服与帮助': 'Help & support',
  '隐私与安全': 'Privacy & security',
  '设置': 'Settings',
};
