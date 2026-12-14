import 'package:flutter/material.dart';

import '../../core/auth/auth_service.dart';
import '../../core/l10n/app_strings.dart';

Future<bool> requireSignIn(
  BuildContext context, {
  required String reason,
}) async {
  if (AuthService.instance.isSignedIn) return true;

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (_) => AuthDialog(reason: reason),
  );

  return result ?? false;
}

class AuthDialog extends StatefulWidget {
  const AuthDialog({super.key, this.reason = ''});

  final String reason;

  @override
  State<AuthDialog> createState() => _AuthDialogState();
}

class _AuthDialogState extends State<AuthDialog> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _completed = false;
  bool _register = false;
  bool _busy = false;
  String? _message;
  bool _messageIsError = true;

  @override
  void initState() {
    super.initState();
    AuthService.instance.addListener(_handleAuthStateChanged);
  }

  void _handleAuthStateChanged() {
    if (!mounted || _completed || !AuthService.instance.isSignedIn) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;

    _completed = true;
    Navigator.of(context).pop(true);
  }

  String? _reasonText(bool isZh) {
    switch (widget.reason) {
      case 'view_following_feed':
        return isZh ? '登录后即可查看你关注的创作者动态。' : 'Log in to see updates from creators you follow.';
      case 'create':
        return isZh ? '登录后即可发布内容、保存草稿并管理作品。' : 'Log in to publish content, save drafts and manage your work.';
      case 'like':
        return isZh ? '登录后即可点赞并表达你的态度。' : 'Log in to like posts and show your support.';
      case 'comment':
        return isZh ? '登录后即可参与评论和讨论。' : 'Log in to join the conversation.';
      case 'follow':
        return isZh ? '登录后即可关注创作者。' : 'Log in to follow creators.';
      case 'message':
        return isZh ? '登录后即可发送和接收消息。' : 'Log in to send and receive messages.';
      case 'save':
        return isZh ? '登录后即可收藏内容。' : 'Log in to save content.';
      case 'purchase':
        return isZh ? '登录后即可管理收货信息和订单。' : 'Log in to manage delivery details and orders.';
      default:
        return null;
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _busy = true;
      _message = null;
    });

    try {
      if (_register) {
        final response = await AuthService.instance.signUp(
          _email.text.trim(),
          _password.text,
        );

        if (!mounted) return;
        if (response.session != null && !_completed) {
          _completed = true;
          Navigator.of(context).pop(true);
        } else {
          setState(() {
            _messageIsError = false;
            _message = AppStrings.of(context).isZh
                ? '注册成功，请前往邮箱完成验证后登录。'
                : 'Account created. Check your email to verify it before signing in.';
          });
        }
      } else {
        await AuthService.instance.signInWithPassword(
          _email.text.trim(),
          _password.text,
        );
        if (mounted && !_completed) {
          _completed = true;
          Navigator.of(context).pop(true);
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _messageIsError = true;
          _message = _friendlyError(error, AppStrings.of(context).isZh);
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendlyError(Object error, bool isZh) {
    final raw = error.toString();
    final normalized = raw.toLowerCase();

    if (normalized.contains('invalid login credentials')) {
      return isZh ? '邮箱或密码不正确。' : 'Email or password is incorrect.';
    }
    if (normalized.contains('email not confirmed')) {
      return isZh ? '邮箱尚未验证，请先检查验证邮件。' : 'Please verify your email first.';
    }
    if (normalized.contains('user already registered')) {
      return isZh ? '该邮箱已注册，请直接登录。' : 'This email is already registered. Please log in.';
    }
    if (normalized.contains('supabase has not been configured')) {
      return isZh ? '服务尚未配置完成，请稍后再试。' : 'The service is not configured yet.';
    }
    return isZh ? '操作失败：$raw' : 'Unable to continue: $raw';
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_handleAuthStateChanged);
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final isZh = strings.isZh;
    final reasonText = _reasonText(isZh);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'LikeDo',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    tooltip: isZh ? '关闭' : 'Close',
                    onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Text(
                _register
                    ? (isZh ? '创建账号' : 'Create account')
                    : strings.login,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (reasonText != null) ...[
                const SizedBox(height: 6),
                Text(
                  reasonText,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
              const SizedBox(height: 16),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: InputDecoration(labelText: isZh ? '邮箱' : 'Email'),
                validator: (value) {
                  final email = value?.trim() ?? '';
                  final valid = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email);
                  if (!valid) return isZh ? '请输入有效的邮箱地址。' : 'Enter a valid email address.';
                  return null;
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _password,
                obscureText: true,
                decoration: InputDecoration(labelText: isZh ? '密码' : 'Password'),
                validator: (value) {
                  if ((value ?? '').isEmpty) {
                    return isZh ? '请输入密码。' : 'Enter your password.';
                  }
                  if (_register && (value ?? '').length < 6) {
                    return isZh ? '密码至少需要 6 位。' : 'Password must be at least 6 characters.';
                  }
                  return null;
                },
              ),
              if (_message != null) ...[
                const SizedBox(height: 10),
                Text(
                  _message!,
                  style: TextStyle(
                    color: _messageIsError
                        ? Theme.of(context).colorScheme.error
                        : Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(
                  _busy
                      ? '...'
                      : (_register
                          ? (isZh ? '注册' : 'Sign up')
                          : (isZh ? '登录' : 'Log in')),
                ),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _register = !_register;
                          _message = null;
                          _formKey.currentState?.reset();
                        }),
                child: Text(
                  _register
                      ? (isZh ? '已有账号？登录' : 'Already have an account? Log in')
                      : (isZh ? '创建新账号' : 'Create an account'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
