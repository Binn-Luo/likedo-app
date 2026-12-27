import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/shorts/data/shorts_share_content.dart';

void main() {
  group('buildShortsShareText', () {
    test('includes creator, title and description without inventing a link', () {
      final text = buildShortsShareText(
        username: 'creator',
        title: 'A short film',
        description: 'Behind the scenes',
        isZh: false,
      );

      expect(text, contains('@creator'));
      expect(text, contains('A short film'));
      expect(text, contains('Behind the scenes'));
      expect(text, isNot(contains('https://')));
    });

    test('uses localized fallback when the post has no text', () {
      expect(
        buildShortsShareText(
          username: '',
          title: '',
          description: null,
          isZh: true,
        ),
        '看看 LikeDo 上的精彩短视频',
      );
    });
  });
}
