import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/core/l10n/app_strings.dart';
import 'package:likedo/features/home/data/feed_post.dart';
import 'package:likedo/features/home/presentation/home_feed_media_preview.dart';

FeedPost makePost(
  String type, {
  String? mediaUrl,
  String? thumbnailUrl,
  List<String> mediaUrls = const [],
}) =>
    FeedPost(
      id: 'post-$type',
      authorId: 'creator-1',
      contentType: type,
      title: 'A sample $type post',
      description: 'Description',
      likeCount: 0,
      commentCount: 0,
      createdAt: DateTime.utc(2026, 12, 26),
      authorName: 'Creator',
      username: 'creator',
      avatarUrl: null,
      mediaUrl: mediaUrl,
      thumbnailUrl: thumbnailUrl,
      mediaUrls: mediaUrls,
    );

Future<void> pumpPreview(
  WidgetTester tester,
  FeedPost post, {
  Locale locale = const Locale('en'),
}) async {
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
      home: Scaffold(
        body: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: HomeFeedMediaPreview(post: post),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('long video uses a 16:9 thumbnail surface and play affordance',
      (tester) async {
    await pumpPreview(
      tester,
      makePost('video', thumbnailUrl: 'https://example.com/video.jpg'),
    );

    final ratio = tester.widget<AspectRatio>(find.byType(AspectRatio));
    expect(ratio.aspectRatio, closeTo(16 / 9, 0.001));
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('image post uses a 16:9 media surface', (tester) async {
    await pumpPreview(
      tester,
      makePost('image', mediaUrl: 'https://example.com/image.jpg'),
    );

    final ratio = tester.widget<AspectRatio>(find.byType(AspectRatio));
    expect(ratio.aspectRatio, closeTo(16 / 9, 0.001));
    expect(find.byType(Image), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('image-text post uses a 4:3 swipeable multi-image carousel',
      (tester) async {
    await pumpPreview(
      tester,
      makePost(
        'image_text',
        mediaUrl: 'https://example.com/first.jpg',
        mediaUrls: const [
          'https://example.com/first.jpg',
          'https://example.com/second.jpg',
          'https://example.com/third.jpg',
        ],
      ),
    );

    final ratio = tester.widget<AspectRatio>(find.byType(AspectRatio));
    expect(ratio.aspectRatio, closeTo(4 / 3, 0.001));
    expect(find.byType(PageView), findsOneWidget);
    expect(find.text('1/3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('text-only post does not reserve an empty media area',
      (tester) async {
    await pumpPreview(tester, makePost('text'));

    expect(find.byType(AspectRatio), findsNothing);
    expect(find.byType(Image), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('live post without a thumbnail still shows a LIVE badge',
      (tester) async {
    await pumpPreview(tester, makePost('live'));

    final ratio = tester.widget<AspectRatio>(find.byType(AspectRatio));
    expect(ratio.aspectRatio, closeTo(16 / 9, 0.001));
    expect(find.text('LIVE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('live badge is localized in Chinese', (tester) async {
    await pumpPreview(
      tester,
      makePost('live'),
      locale: const Locale('zh'),
    );

    expect(find.text('直播'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('collection cover uses a 16:9 media surface', (tester) async {
    await pumpPreview(
      tester,
      makePost('collection', mediaUrl: 'https://example.com/cover.jpg'),
    );

    final ratio = tester.widget<AspectRatio>(find.byType(AspectRatio));
    expect(ratio.aspectRatio, closeTo(16 / 9, 0.001));
    expect(tester.takeException(), isNull);
  });
}
