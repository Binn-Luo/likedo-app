import 'package:flutter/material.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/l10n/app_strings.dart';

class PrivacySecurityScreen extends StatefulWidget {
  const PrivacySecurityScreen({super.key});

  @override
  State<PrivacySecurityScreen> createState() => _PrivacySecurityScreenState();
}

class _PrivacySecurityScreenState extends State<PrivacySecurityScreen> {
  bool _saving = false;

  Future<void> _changePassword() async {
    final session = AuthService.instance.sessionSnapshot;
    if (session.userId == null) return;
    final zh = AppStrings.of(context).isZh;
    final password = TextEditingController();
    final confirmation = TextEditingController();
    String? validationError;

    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refreshDialog) => AlertDialog(
          title: Text(zh ? '修改密码' : 'Change password'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: password,
                obscureText: true,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: zh ? '新密码' : 'New password',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirmation,
                obscureText: true,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: zh ? '确认新密码' : 'Confirm new password',
                ),
              ),
              if (validationError != null) ...[
                const SizedBox(height: 8),
                Text(
                  validationError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(zh ? '取消' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (password.text.length < 8) {
                  refreshDialog(() => validationError =
                      zh ? '密码至少需要 8 个字符。' : 'Use at least 8 characters.');
                  return;
                }
                if (password.text != confirmation.text) {
                  refreshDialog(() => validationError =
                      zh ? '两次输入的密码不一致。' : 'The passwords do not match.');
                  return;
                }
                Navigator.pop(dialogContext, password.text);
              },
              child: Text(zh ? '保存' : 'Save'),
            ),
          ],
        ),
      ),
    );

    final newPassword = value;
    password.dispose();
    confirmation.dispose();
    if (newPassword == null || !mounted) return;
    if (!AuthService.instance.isCurrentSession(session)) return;

    setState(() => _saving = true);
    try {
      await AuthService.instance.updatePassword(newPassword);
      if (!mounted || !AuthService.instance.isCurrentSession(session)) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(zh ? '密码已更新。' : 'Password updated.')),
      );
    } catch (_) {
      if (!mounted || !AuthService.instance.isCurrentSession(session)) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            zh ? '密码更新失败，请检查网络后重试。' : 'Could not update password. Check your connection and retry.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = AppStrings.of(context).isZh;
    final user = AuthService.instance.currentUser;
    return Scaffold(
      appBar: AppBar(
        title: Text(zh ? '隐私与安全' : 'Privacy & security'),
      ),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
            child: Text(
              zh ? '账户安全' : 'Account security',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.email_outlined),
            title: Text(zh ? '登录邮箱' : 'Sign-in email'),
            subtitle: Text(user?.email ?? (zh ? '未登录' : 'Not signed in')),
            trailing: Icon(
              user?.emailConfirmedAt != null ? Icons.verified_outlined : Icons.info_outline,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.lock_outline),
            title: Text(zh ? '修改密码' : 'Change password'),
            subtitle: Text(zh ? '设置新的登录密码' : 'Set a new sign-in password'),
            trailing: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.chevron_right),
            onTap: _saving || user == null ? null : _changePassword,
          ),
          const Divider(height: 32),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              zh ? '隐私提示' : 'Privacy reminders',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.devices_outlined),
            title: Text(zh ? '共享设备使用后退出登录' : 'Sign out on shared devices'),
            subtitle: Text(
              zh
                  ? '请勿在公共设备上保存登录状态。退出后，当前设备上的账号会话将结束。'
                  : 'Avoid keeping your account signed in on shared devices. Signing out ends the active session on this device.',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: Text(zh ? '个人资料与内容可见性' : 'Profile and content visibility'),
            subtitle: Text(
              zh
                  ? '发布内容的可见范围由发布时选择的权限决定。发布前请检查可见性设置。'
                  : 'Post visibility follows the audience setting selected when publishing. Review it before posting.',
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              zh
                  ? '此页面目前提供账户密码管理和基础隐私提示。账号注销、数据导出、设备会话管理及完整隐私政策入口仍需后端与合规流程支持，尚未开放。'
                  : 'This page currently provides password management and basic privacy reminders. Account deletion, data export, session management across devices, and the full privacy policy require backend and compliance work and are not available yet.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
