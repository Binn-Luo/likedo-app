import 'package:flutter/material.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/l10n/app_locale_controller.dart';
import '../../../core/l10n/app_strings.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _confirmSignOut(BuildContext context, bool isZh) async {
    // The confirmation belongs to the session that opened it. Never let an
    // old dialog sign out a different account after an identity transition.
    final signOutSession = AuthService.instance.sessionSnapshot;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isZh ? '退出登录' : 'Log out'),
        content: Text(
          isZh ? '确定要退出当前账号吗？' : 'Are you sure you want to log out?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(isZh ? '取消' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(isZh ? '退出登录' : 'Log out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    if (!AuthService.instance.isCurrentSession(signOutSession)) return;

    try {
      await AuthService.instance.signOut();
      if (context.mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isZh ? '退出登录失败，请重试。' : 'Could not log out. Please try again.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final isZh = strings.isZh;

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.settings),
      ),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
            child: Text(
              strings.chooseLanguage,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.language),
            title: Text(strings.language),
            subtitle: Text(strings.languageDescription),
          ),
          RadioListTile<String>(
            value: 'zh',
            groupValue: appLocaleController.locale.languageCode,
            title: Text(strings.simplifiedChinese),
            onChanged: (value) {
              if (value != null) {
                appLocaleController.setLocale(Locale(value));
              }
            },
          ),
          RadioListTile<String>(
            value: 'en',
            groupValue: appLocaleController.locale.languageCode,
            title: const Text('English'),
            onChanged: (value) {
              if (value != null) {
                appLocaleController.setLocale(Locale(value));
              }
            },
          ),
          if (AuthService.instance.isSignedIn) ...[
            const Divider(height: 32),
            ListTile(
              leading: const Icon(Icons.logout),
              title: Text(isZh ? '退出登录' : 'Log out'),
              textColor: Theme.of(context).colorScheme.error,
              iconColor: Theme.of(context).colorScheme.error,
              onTap: () => _confirmSignOut(context, isZh),
            ),
          ],
        ],
      ),
    );
  }
}
