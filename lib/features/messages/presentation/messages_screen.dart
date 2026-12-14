import 'package:flutter/material.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';

class MessagesScreen extends StatelessWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);

    return AnimatedBuilder(
      animation: AuthService.instance,
      builder: (context, _) {
        if (!AuthService.instance.isSignedIn) {
          return Scaffold(
            appBar: AppBar(title: Text(strings.messages)),
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.chat_bubble_outline, size: 48),
                  const SizedBox(height: 12),
                  Text(
                    strings.isZh
                        ? '登录后查看私信和通知'
                        : 'Sign in to view messages and notifications',
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => requireSignIn(
                      context,
                      reason: 'messages',
                    ),
                    child: Text(strings.login),
                  ),
                ],
              ),
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(title: Text(strings.messages)),
          body: ListView(
            children: [
              ListTile(
                leading: const Icon(Icons.notifications_none),
                title: Text(strings.isZh ? '互动通知' : 'Activity'),
              ),
              ListTile(
                leading: const Icon(Icons.person_add_alt),
                title: Text(strings.isZh ? '关注提醒' : 'New followers'),
              ),
              ListTile(
                leading: const Icon(Icons.campaign_outlined),
                title: Text(
                  strings.isZh ? '系统通知' : 'System notifications',
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
