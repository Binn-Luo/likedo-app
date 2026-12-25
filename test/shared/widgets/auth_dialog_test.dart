import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/core/l10n/app_strings.dart';
import 'package:likedo/shared/widgets/auth_dialog.dart';

void main() {
  testWidgets('sign-in dialog explains the requested action and can be dismissed',
      (tester) async {
    bool? result;

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const [AppStringsDelegate()],
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await requireSignIn(context, reason: 'publish');
              },
              child: const Text('Open sign-in'),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    await tester.tap(find.text('Open sign-in'));
    await tester.pumpAndSettle();

    expect(find.text('Sign in to create and publish posts.'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    expect(result, isFalse);
    expect(find.text('Sign in to create and publish posts.'), findsNothing);
  });

  testWidgets('registration rejects passwords shorter than eight characters',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const [AppStringsDelegate()],
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => requireSignIn(context, reason: 'publish'),
              child: const Text('Open sign-in'),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Open sign-in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'creator@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), '1234567');
    await tester.tap(find.text('Sign up'));
    await tester.pumpAndSettle();

    expect(find.text('Password must be at least 8 characters.'), findsOneWidget);
  });

  testWidgets('sign-in dialog remains scrollable on a compact screen with keyboard open',
      (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const [AppStringsDelegate()],
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => requireSignIn(context, reason: 'publish'),
              child: const Text('Open sign-in'),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Open sign-in'));
    await tester.pumpAndSettle();

    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
