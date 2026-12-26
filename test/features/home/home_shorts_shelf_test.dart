import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/core/l10n/app_strings.dart';
import 'package:likedo/features/home/data/feed_post.dart';
import 'package:likedo/features/home/presentation/home_shorts_shelf.dart';

void main() {
  FeedPost post(String id, {String? thumbnailUrl}) => FeedPost(
        id: id,
        authorId: 'author-$id',
        contentType: 'short_video',
        title: 'Short $id',
        description: null,
        likeCount: 0,
        commentCount: 0,
        createdAt: DateTime.utc(2026, 12, 26),
        authorName: 'Creator $id',
        username: 'creator_$id',
        avatarUrl: null,
        mediaUrl: 'https://example.com/$id.mp4',
        thumbnailUrl: thumbnailUrl,
      );

  Future<void> pumpShelf(
    WidgetTester tester, {
    required Locale locale,
  }) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 800);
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
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomeShortsShelf(
              posts: [post('one'), post('two'), post('three')],
              title: locale.languageCode == 'zh' ? '短视频' : 'Shorts',
              onPostTap: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('renders two Shorts columns without overflow at 320px in Chinese',
      (tester) async {
    await pumpShelf(tester, locale: const Locale('zh'));

    expect(find.byType(Card), findsNWidgets(3));
    expect(find.text('短视频'), findsOneWidget);
    expect(find.text('视频预览'), findsNWidgets(3));
    expect(tester.takeException(), isNull);

    final firstCard = tester.getSize(find.byType(Card).at(0));
    final secondCard = tester.getSize(find.byType(Card).at(1));
    expect(firstCard.width, closeTo(secondCard.width, 0.1));
    expect(firstCard.width, lessThan(160));

    final ratios = tester.widgetList<AspectRatio>(find.byType(AspectRatio));
    expect(ratios, hasLength(3));
    for (final ratio in ratios) {
      expect(ratio.aspectRatio, closeTo(9 / 16, 0.001));
    }
  });

  testWidgets('renders the Shorts fallback in English at 320px',
      (tester) async {
    await pumpShelf(tester, locale: const Locale('en'));

    expect(find.text('Shorts'), findsOneWidget);
    expect(find.text('Video preview'), findsNWidgets(3));
    expect(find.text('Short one'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
