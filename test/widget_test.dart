import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/app/likedo_app.dart';

void main() {
  testWidgets('LikeDo app starts successfully', (tester) async {
    await tester.pumpWidget(const LikeDoApp());
    await tester.pump();

    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
