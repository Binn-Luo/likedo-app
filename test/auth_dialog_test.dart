import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/core/l10n/app_strings.dart';
import 'package:likedo/shared/widgets/auth_dialog.dart';

Widget _testApp() {
  return MaterialApp(
    locale: const Locale('zh'),
    supportedLocales: AppStrings.supportedLocales,
    localizationsDelegates: const [
      AppStringsDelegate(),
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const AuthDialog(),
            ),
            child: const Text('打开登录'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('登录弹窗可通过关闭按钮退出', (tester) async {
    await tester.pumpWidget(_testApp());
    await tester.tap(find.text('打开登录'));
    await tester.pumpAndSettle();

    expect(find.byType(AuthDialog), findsOneWidget);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();

    expect(find.byType(AuthDialog), findsNothing);
    expect(find.text('打开登录'), findsOneWidget);
  });

  testWidgets('登录表单拒绝无效邮箱', (tester) async {
    await tester.pumpWidget(_testApp());
    await tester.tap(find.text('打开登录'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, '登录'));
    await tester.pumpAndSettle();

    expect(find.text('请输入有效的邮箱地址。'), findsOneWidget);
    expect(find.byType(AuthDialog), findsOneWidget);
  });
}
