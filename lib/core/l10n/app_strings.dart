import 'package:flutter/widgets.dart';

class AppStrings {
  const AppStrings(this.locale);

  final Locale locale;

  static const supportedLocales = [
    Locale('zh'),
    Locale('en'),
  ];

  static AppStrings of(BuildContext context) =>
      Localizations.of<AppStrings>(context, AppStrings)!;

  bool get isZh => locale.languageCode == 'zh';

  String get home => isZh ? '首页' : 'Home';
  String get shorts => isZh ? '短视频' : 'Shorts';
  String get create => isZh ? '发布' : 'Create';
  String get messages => isZh ? '消息' : 'Messages';
  String get profile => isZh ? '个人' : 'Profile';

  String get recommended => isZh ? '推荐' : 'For You';
  String get following => isZh ? '关注' : 'Following';
  String get live => isZh ? '直播' : 'Live';
  String get audio => isZh ? '音频' : 'Audio';
  String get nearby => isZh ? '附近' : 'Nearby';
  String get marketplace => isZh ? '商城' : 'Shop';
  String get dynamic => isZh ? '动态' : 'Dynamic';
  String get all => isZh ? '全部' : 'All';

  String get login => isZh ? '登录 / 注册' : 'Log in / Sign up';
  String get guest => isZh ? '游客模式' : 'Guest mode';

  String get settings => isZh ? '设置' : 'Settings';
  String get language => isZh ? '语言' : 'Language';
  String get chooseLanguage => isZh ? '选择应用语言' : 'Choose app language';
  String get simplifiedChinese => isZh ? '简体中文' : 'Simplified Chinese';
  String get english => isZh ? '英语' : 'English';
  String get languageDescription =>
      isZh ? '选择 LikeDo 的显示语言' : 'Choose the display language for LikeDo';
}

class AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const AppStringsDelegate();

  @override
  bool isSupported(Locale locale) => ['zh', 'en'].contains(locale.languageCode);

  @override
  Future<AppStrings> load(Locale locale) async => AppStrings(locale);

  @override
  bool shouldReload(AppStringsDelegate old) => false;
}
