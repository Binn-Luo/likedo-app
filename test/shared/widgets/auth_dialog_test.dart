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
}
