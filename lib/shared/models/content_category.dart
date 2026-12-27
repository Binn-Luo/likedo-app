enum ContentCategory {
  learning('learning', '学习', 'Learning'),
  music('music', '音乐', 'Music'),
  movies('movies', '电影', 'Movies'),
  variety('variety', '综艺', 'Variety'),
  shortDrama('short_drama', '短剧', 'Short drama'),
  gaming('gaming', '游戏', 'Gaming'),
  imageText('image_text', '图文', 'Image & text'),
  shortVideo('short_video', '短视频', 'Short video'),
  longVideo('long_video', '长视频', 'Long video'),
  food('food', '美食', 'Food'),
  travel('travel', '旅行', 'Travel'),
  technology('technology', '科技', 'Technology'),
  sports('sports', '运动', 'Sports'),
  photography('photography', '摄影', 'Photography');

  const ContentCategory(this.key, this.chineseLabel, this.englishLabel);

  /// Categories exposed in the Home discovery dropdown. Keep this curated
  /// list aligned with the agreed Home navigation taxonomy; creator tagging
  /// may support a broader taxonomy independently.
  static const List<ContentCategory> homeDiscoveryValues = [
    learning,
    music,
    movies,
    variety,
    shortDrama,
    gaming,
    imageText,
  ];

  final String key;
  final String chineseLabel;
  final String englishLabel;

  String label(bool isChinese) => isChinese ? chineseLabel : englishLabel;

  static ContentCategory? fromKey(String? key) {
    if (key == null) return null;
    for (final category in values) {
      if (category.key == key) return category;
    }
    return null;
  }
}
