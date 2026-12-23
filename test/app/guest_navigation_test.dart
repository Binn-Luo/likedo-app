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

    Finder destination(int index) => find.byType(NavigationDestination).at(index);
    final navigationBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(
      navigationBar.labelBehavior,
      NavigationDestinationLabelBehavior.alwaysHide,
    );

    await tester.tap(destination(1));
    await tester.pumpAndSettle();
    expect(find.text('Short-video service is not configured'), findsOneWidget);

    await tester.tap(destination(2));
    await tester.pumpAndSettle();
    expect(find.text('Short video'), findsOneWidget);

    await tester.tap(destination(3));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to use direct and group chats'), findsOneWidget);

    await tester.tap(destination(4));
    await tester.pumpAndSettle();
    expect(find.text('Guest mode'), findsOneWidget);
    expect(find.text('My Works'), findsNothing);
    expect(find.text('我的作品'), findsNothing);

    await tester.tap(find.text('All features'));
    await tester.pumpAndSettle();
    expect(find.text('All features'), findsOneWidget);
    expect(find.text('Store'), findsOneWidget);
    expect(find.text('Cart'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Returning to Home from another tab and tapping All once opens categories.
    await tester.tap(destination(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All').first);
    await tester.pumpAndSettle();
    expect(find.text('Learning'), findsOneWidget);

    // Guests can select Following without being forced into the auth modal.
    await tester.tap(find.text('Following').first);
    await tester.pumpAndSettle();
    expect(
      find.text('Sign in to see creators you follow. Public content remains available without an account.'),
      findsOneWidget,
    );
  });
}
