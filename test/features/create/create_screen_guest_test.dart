import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/core/l10n/app_strings.dart';
import 'package:likedo/features/create/presentation/create_screen.dart';

void main() {
  testWidgets('guests can browse Create options and dismiss sign-in gate',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const [AppStringsDelegate()],
        home: const CreateScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Short video'), findsOneWidget);
    expect(find.text('Long video'), findsOneWidget);
    expect(find.text('Image & text'), findsOneWidget);
    expect(find.text('Text post'), findsOneWidget);
    expect(find.text('Collections'), findsOneWidget);
    expect(find.text('Go live'), findsOneWidget);
    expect(find.text('Drafts'), findsOneWidget);

    await tester.tap(find.text('Short video'));
    await tester.pumpAndSettle();

    expect(find.text('Sign in to create and publish posts.'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    expect(find.text('Short video'), findsOneWidget);
    expect(find.text('Sign in to create and publish posts.'), findsNothing);
  });
}
