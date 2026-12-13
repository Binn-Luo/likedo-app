import 'package:flutter/material.dart';
import '../../core/auth/auth_service.dart';
import '../../core/l10n/app_strings.dart';

Future<bool> requireSignIn(BuildContext context, {required String reason}) async {
  if (AuthService.instance.isSignedIn) return true;
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (_) => const AuthDialog(),
  );
  return result ?? false;
}

class AuthDialog extends StatefulWidget {
  const AuthDialog({super.key});
  @override
  State<AuthDialog> createState() => _AuthDialogState();
}

class _AuthDialogState extends State<AuthDialog> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    setState(() { _busy = true; _error = null; });
    try {
      if (_register) {
        await AuthService.instance.signUp(_email.text.trim(), _password.text);
        if (mounted) setState(() => _error = 'Check your email to confirm registration.');
      } else {
        await AuthService.instance.signInWithPassword(_email.text.trim(), _password.text);
        if (mounted) Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() { _email.dispose(); _password.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [const Expanded(child: Text('LikeDo', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold))),
            IconButton(onPressed: () => Navigator.of(context).pop(false), icon: const Icon(Icons.close))]),
          Text(_register ? (s.isZh ? '创建账号' : 'Create account') : s.login,
            style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(controller: _email, keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(labelText: s.isZh ? '邮箱' : 'Email')),
          const SizedBox(height: 10),
          TextField(controller: _password, obscureText: true,
            decoration: InputDecoration(labelText: s.isZh ? '密码' : 'Password')),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: const TextStyle(color: Colors.red))),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _submit,
            child: Text(_busy ? '...' : (_register ? (s.isZh ? '注册' : 'Sign up') : (s.isZh ? '登录' : 'Log in')))),
          TextButton(onPressed: _busy ? null : () => setState(() { _register = !_register; _error = null; }),
            child: Text(_register ? (s.isZh ? '已有账号？登录' : 'Already have an account? Log in') : (s.isZh ? '创建新账号' : 'Create an account'))),
        ]),
      ),
    );
  }
}
