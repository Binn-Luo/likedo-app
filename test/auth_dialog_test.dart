import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/core/l10n/app_strings.dart';
import 'package:likedo/shared/widgets/auth_dialog.dart';

const _openDialogKey = Key('open-auth-dialog');

Widget _testApp({String reason = ''}) {
  return MaterialApp(
    locale: const Locale('zh'),
    supportedLocales: AppStrings.supportedLocales,
    localizationsDelegates: const [
      AppStringsDelegate(),
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: ElevatedButton(
            key: _openDialogKey,
            onPressed: () {
              showDialog<void>(
                context: context,
                builder: (_) => AuthDialog(reason: reason),
              );
            },
            child: const Text('Open auth dialog'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('auth dialog can be dismissed with close button', (tester) async {
    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();
    expect(find.byKey(_openDialogKey), findsOneWidget);

    await tester.tap(find.byKey(_openDialogKey));
    await tester.pumpAndSettle();

    expect(find.byType(AuthDialog), findsOneWidget);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();

    expect(find.byType(AuthDialog), findsNothing);
    expect(find.byKey(_openDialogKey), findsOneWidget);
  });

  testWidgets('auth dialog rejects an invalid email', (tester) async {
    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();
    expect(find.byKey(_openDialogKey), findsOneWidget);

    await tester.tap(find.byKey(_openDialogKey));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, '登录'));
    await tester.pumpAndSettle();

    expect(find.text('请输入有效的邮箱地址。'), findsOneWidget);
    expect(find.byType(AuthDialog), findsOneWidget);
  });

  testWidgets('auth dialog explains why sign-in is required in Chinese', (tester) async {
    await tester.pumpWidget(_testApp(reason: 'create'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(_openDialogKey));
    await tester.pumpAndSettle();

    expect(find.text('登录后即可发布内容、保存草稿并管理作品。'), findsOneWidget);
  });
}
