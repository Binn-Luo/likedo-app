import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class AppLocaleController extends ChangeNotifier {
  static const _storageKey = 'likedо_app_language';
  static const _storage = FlutterSecureStorage();

  Locale _locale = const Locale('zh');

  Locale get locale => _locale;

  Future<void> load() async {
    try {
      final saved = await _storage.read(key: _storageKey);
      if (saved == 'zh' || saved == 'en') {
        _locale = Locale(saved!);
      }
    } catch (_) {
      _locale = const Locale('zh');
    }
  }

  Future<void> setLocale(Locale locale) async {
    if (locale.languageCode != 'zh' && locale.languageCode != 'en') {
      return;
    }

    _locale = Locale(locale.languageCode);
    notifyListeners();

    try {
      await _storage.write(
        key: _storageKey,
        value: locale.languageCode,
      );
    } catch (_) {
      // 即使设备存储暂时不可用，本次运行仍可切换语言。
    }
  }
}

final appLocaleController = AppLocaleController();
