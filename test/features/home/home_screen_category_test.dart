import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/core/l10n/app_strings.dart';
import 'package:likedo/features/home/presentation/home_screen.dart';

void main() {
  Future<void> pumpHome(WidgetTester tester, Locale locale) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const [
          AppStringsDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const HomeScreen(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Chinese Home category row opens with the seven agreed entries',
      (tester) async {
    await pumpHome(tester, const Locale('zh'));

    expect(find.text('学习'), findsNothing);
    await tester.tap(find.text('全部').first);
    await tester.pumpAndSettle();

    final categoryList = find.byType(ListView).first;
    for (final label in ['学习', '音乐', '电影', '综艺', '短剧', '游戏', '图文']) {
      for (var attempt = 0;
          attempt < 8 && find.text(label).evaluate().isEmpty;
          attempt++) {
        await tester.drag(categoryList, const Offset(-100, 0));
        await tester.pumpAndSettle();
      }
      expect(find.text(label), findsOneWidget, reason: 'Missing category: $label');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('English Home category row opens with the seven agreed entries',
      (tester) async {
    await pumpHome(tester, const Locale('en'));

    expect(find.text('Learning'), findsNothing);
    await tester.tap(find.text('All').first);
    await tester.pumpAndSettle();

    final categoryList = find.byType(ListView).first;
    for (final label in [
      'Learning',
      'Music',
      'Movies',
      'Variety',
      'Short drama',
      'Gaming',
      'Image & text',
    ]) {
      for (var attempt = 0;
          attempt < 8 && find.text(label).evaluate().isEmpty;
          attempt++) {
        await tester.drag(categoryList, const Offset(-100, 0));
        await tester.pumpAndSettle();
      }
      expect(find.text(label), findsOneWidget, reason: 'Missing category: $label');
    }
    expect(tester.takeException(), isNull);
  });
}
