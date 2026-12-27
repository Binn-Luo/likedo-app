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

/// Returns whether the Home feed should request another page before the
/// user reaches the end. This also fills short first pages that do not make
/// the scroll view tall enough to produce a scroll notification.
bool shouldPrefetchHomeFeedPage({
  required double extentAfter,
  required bool isLoading,
  required bool isLoadingMore,
  required bool hasMore,
  double threshold = 560,
}) =>
    hasMore && !isLoading && !isLoadingMore && extentAfter < threshold;

/// Detects the known deployment gap where the server has not yet deployed
/// the post category column. The UI can then offer an explicit unfiltered feed.
bool isHomeCategorySchemaUnavailable(String? error) =>
    error?.contains('CONTENT_CATEGORY_SCHEMA_NOT_DEPLOYED') ?? false;
