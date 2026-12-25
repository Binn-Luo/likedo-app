import 'package:flutter/material.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/auth/password_policy.dart';
import '../../../core/l10n/app_strings.dart';

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _savePassword() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await AuthService.instance.updatePassword(_password.text);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final successMessage = AppStrings.of(context).isZh
          ? '密码已更新，请使用新密码登录。'
          : 'Password updated. Use your new password next time you log in.';
      AuthService.instance.completePasswordRecovery();
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = AppStrings.of(context).isZh
            ? '密码更新失败，请重新打开邮件中的重置链接后再试。'
            : 'Could not update the password. Reopen the reset link from your email and try again.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = AppStrings.of(context).isZh;

    return Scaffold(
      appBar: AppBar(
        title: Text(isZh ? '重置密码' : 'Reset password'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isZh ? '设置新密码' : 'Choose a new password',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isZh
                          ? '请设置至少 ${PasswordPolicy.minimumLength} 位的新密码。'
                          : 'Your new password must contain at least ${PasswordPolicy.minimumLength} characters.',
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: _password,
                      obscureText: true,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: InputDecoration(
                        labelText: isZh ? '新密码' : 'New password',
                      ),
                      validator: (value) {
                        if (!PasswordPolicy.isValid(value)) {
                          return isZh
                              ? '密码至少需要 ${PasswordPolicy.minimumLength} 位。'
                              : 'Password must be at least ${PasswordPolicy.minimumLength} characters.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _confirmPassword,
                      obscureText: true,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: InputDecoration(
                        labelText: isZh ? '确认新密码' : 'Confirm new password',
                      ),
                      validator: (value) {
                        if (value != _password.text) {
                          return isZh ? '两次输入的密码不一致。' : 'Passwords do not match.';
                        }
                        return null;
                      },
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _busy ? null : _savePassword,
                      child: Text(
                        _busy
                            ? '...'
                            : (isZh ? '保存新密码' : 'Save new password'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
