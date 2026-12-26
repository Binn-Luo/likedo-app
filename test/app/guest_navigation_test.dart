import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/app/app_router.dart';
import 'package:likedo/core/l10n/app_strings.dart';

void main() {
  testWidgets('guests can open all five main tabs without an auth redirect',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp.router(
        locale: const Locale('en'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const [AppStringsDelegate()],
        routerConfig: appRouter,
      ),
    );
    await tester.pumpAndSettle();

    Finder destination(String label) => find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(label),
        );

    expect(destination('Home'), findsOneWidget);

    await tester.tap(find.text('Following').first);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Sign in to see creators you follow. Browse public posts for now.',
      ),
      findsOneWidget,
    );
    expect(find.text('Sign in to use direct and group chats'), findsNothing);

    await tester.tap(destination('Shorts'));
    await tester.pumpAndSettle();
    expect(find.text('Short-video service is not configured'), findsOneWidget);

    await tester.tap(destination('Create'));
    await tester.pumpAndSettle();
    expect(find.text('Short video'), findsOneWidget);

    await tester.tap(destination('Messages'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to use direct and group chats'), findsOneWidget);

    await tester.tap(destination('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Guest mode'), findsOneWidget);
  });
}
