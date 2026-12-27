import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/shared/models/content_category.dart';

void main() {
  test('content category keys are unique and stable', () {
    final keys = ContentCategory.values.map((item) => item.key).toList();
    expect(keys.toSet(), hasLength(keys.length));
    expect(keys, containsAll([
      'learning', 'music', 'movies', 'variety', 'short_drama', 'gaming',
      'image_text', 'short_video', 'long_video', 'food', 'travel',
      'technology', 'sports', 'photography',
    ]));
  });

  test('Home discovery dropdown exposes only the seven agreed categories', () {
    expect(
      ContentCategory.homeDiscoveryValues.map((item) => item.key).toList(),
      ['learning', 'music', 'movies', 'variety', 'short_drama', 'gaming', 'image_text'],
    );
    expect(ContentCategory.homeDiscoveryValues.map((item) => item.label(true)),
        ['学习', '音乐', '电影', '综艺', '短剧', '游戏', '图文']);
    expect(ContentCategory.homeDiscoveryValues.map((item) => item.label(false)),
        ['Learning', 'Music', 'Movies', 'Variety', 'Short drama', 'Gaming', 'Image & text']);
  });

  test('category labels are localized and keys map back to enum values', () {
    expect(ContentCategory.travel.label(true), '旅行');
    expect(ContentCategory.travel.label(false), 'Travel');
    expect(ContentCategory.fromKey('travel'), ContentCategory.travel);
    expect(ContentCategory.fromKey('unknown'), isNull);
  });
}
