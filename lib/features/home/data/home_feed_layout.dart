import 'feed_post.dart';

/// Groups adjacent Shorts into two-card rows while preserving feed order.
/// Any non-Shorts post flushes the pending row so content families never
/// jump across one another.
List<Object> buildHomeFeedEntries(List<FeedPost> posts) {
  final entries = <Object>[];
  var shortRow = <FeedPost>[];

  void flushShortRow() {
    if (shortRow.isEmpty) return;
    entries.add(List<FeedPost>.unmodifiable(shortRow));
    shortRow = <FeedPost>[];
  }

  for (final post in posts) {
    if (post.contentType == 'short_video') {
      shortRow.add(post);
      if (shortRow.length == 2) flushShortRow();
    } else {
      flushShortRow();
      entries.add(post);
    }
  }
  flushShortRow();
  return entries;
}
