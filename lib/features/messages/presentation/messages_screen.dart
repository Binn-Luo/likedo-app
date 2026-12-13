import 'package:flutter/material.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';

class MessagesScreen extends StatelessWidget {
  const MessagesScreen({super.key});
  @override Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (!AuthService.instance.isSignedIn) return Scaffold(appBar: AppBar(title: Text(s.messages)), body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.chat_bubble_outline, size: 48), const SizedBox(height: 12), Text(s.isZh ? '登录后查看私信和通知' : 'Sign in to view messages and notifications'),
      const SizedBox(height: 12), FilledButton(onPressed: () => requireSignIn(context, reason: 'messages'), child: Text(s.login)),
    ])));
    return Scaffold(appBar: AppBar(title: Text(s.messages)), body: ListView(children: [
      ListTile(leading: const Icon(Icons.notifications_none), title: Text(s.isZh?'互动通知':'Activity')),
      ListTile(leading: const Icon(Icons.person_add_alt), title: Text(s.isZh?'关注提醒':'New followers')),
      ListTile(leading: const Icon(Icons.campaign_outlined), title: Text(s.isZh?'系统通知':'System notifications')),
    ]));
  }
}
