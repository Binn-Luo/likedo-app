import 'package:flutter/material.dart';

import '../../../core/l10n/app_locale_controller.dart';
import '../../../core/l10n/app_strings.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);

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
        ],
      ),
    );
  }
}
