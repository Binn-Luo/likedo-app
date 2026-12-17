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

    // Home's approved primary channel row is All, For You, Following,
    // Live, Nearby, Shop. Audio is a content type, not a primary channel.
    const homeChannels = [
      'All',
      'For You',
      'Following',
      'Live',
      'Nearby',
      'Shop',
    ];
    final channelPositions = <double>[];
    for (final label in homeChannels) {
      final finder = find.text(label);
      expect(finder, findsOneWidget, reason: 'Missing Home channel: $label');
      channelPositions.add(tester.getTopLeft(finder).dx);
    }
    for (var index = 1; index < channelPositions.length; index++) {
      expect(
        channelPositions[index],
        greaterThan(channelPositions[index - 1]),
        reason: 'Home channels are not in the approved order.',
      );
    }
    expect(find.text('Audio'), findsNothing);

    Finder destination(String label) => find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(label),
        );

    expect(destination('Home'), findsOneWidget);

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
