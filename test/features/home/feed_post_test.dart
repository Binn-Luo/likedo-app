import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/home/data/feed_post.dart';
import 'package:likedo/features/home/data/feed_repository.dart';
import 'package:likedo/features/home/data/home_feed_layout.dart';

void main() {
  group('buildHomeFeedEntries', () {
    FeedPost post(String id, String type) => FeedPost(
          id: id,
          authorId: 'author-$id',
          contentType: type,
          title: id,
          description: null,
          likeCount: 0,
          commentCount: 0,
          createdAt: DateTime.utc(2026, 12, 24),
          authorName: 'Creator',
          username: 'creator',
          avatarUrl: null,
          mediaUrl: null,
        );

    test('groups adjacent Shorts into pairs and preserves mixed-feed order', () {
      final entries = buildHomeFeedEntries([
        post('short-1', 'short_video'),
        post('short-2', 'short_video'),
        post('text-1', 'text'),
        post('short-3', 'short_video'),
        post('short-4', 'short_video'),
        post('short-5', 'short_video'),
        post('image-1', 'image_text'),
      ]);

      expect(entries, hasLength(5));
      expect((entries[0] as List<FeedPost>).map((item) => item.id),
          ['short-1', 'short-2']);
      expect((entries[1] as FeedPost).id, 'text-1');
      expect((entries[2] as List<FeedPost>).map((item) => item.id),
          ['short-3', 'short-4']);
      expect((entries[3] as List<FeedPost>).map((item) => item.id),
          ['short-5']);
      expect((entries[4] as FeedPost).id, 'image-1');
    });

    test('keeps non-Shorts content as individual feed entries', () {
      final entries = buildHomeFeedEntries([
        post('long-video', 'video'),
        post('live', 'live'),
        post('collection', 'collection'),
        post('audio', 'audio'),
        post('text', 'text'),
      ]);

      expect(entries.map((entry) => (entry as FeedPost).contentType),
          ['video', 'live', 'collection', 'audio', 'text']);
    });

    test('returns an empty list for an empty feed', () {
      expect(buildHomeFeedEntries(const []), isEmpty);
    });
  });

  group('isHomeCategorySchemaUnavailable', () {
    test('recognizes the missing category column deployment error', () {
      expect(
        isHomeCategorySchemaUnavailable('Bad state: CONTENT_CATEGORY_SCHEMA_NOT_DEPLOYED'),
        isTrue,
      );
    });

    test('does not treat unrelated feed failures as a category schema gap', () {
      expect(isHomeCategorySchemaUnavailable('Network request failed'), isFalse);
      expect(isHomeCategorySchemaUnavailable(null), isFalse);
    });
  });

  group('shouldPrefetchHomeFeedPage', () {
    test('prefetches when the viewport is near the end and another page exists', () {
      expect(
        shouldPrefetchHomeFeedPage(
          extentAfter: 240,
          isLoading: false,
          isLoadingMore: false,
          hasMore: true,
        ),
        isTrue,
      );
    });

    test('fills a viewport when the first page is shorter than the screen', () {
      expect(
        shouldPrefetchHomeFeedPage(
          extentAfter: 0,
          isLoading: false,
          isLoadingMore: false,
          hasMore: true,
        ),
        isTrue,
      );
    });

    test('does not prefetch while loading or after the final page', () {
      expect(
        shouldPrefetchHomeFeedPage(
          extentAfter: 0,
          isLoading: true,
          isLoadingMore: false,
          hasMore: true,
        ),
        isFalse,
      );
      expect(
        shouldPrefetchHomeFeedPage(
          extentAfter: 0,
          isLoading: false,
          isLoadingMore: true,
          hasMore: true,
        ),
        isFalse,
      );
      expect(
        shouldPrefetchHomeFeedPage(
          extentAfter: 0,
          isLoading: false,
          isLoadingMore: false,
          hasMore: false,
        ),
        isFalse,
      );
    });

    test('waits when there is ample content below the viewport', () {
      expect(
        shouldPrefetchHomeFeedPage(
          extentAfter: 900,
          isLoading: false,
          isLoadingMore: false,
          hasMore: true,
        ),
        isFalse,
      );
    });
  });

  group('FeedRepository.mergeResolvedMediaUrls', () {
    test('uses legacy fallback URL when no post media rows resolve', () {
      expect(
        FeedRepository.mergeResolvedMediaUrls(
          const [],
          'https://example.com/legacy-video.mp4',
        ),
        ['https://example.com/legacy-video.mp4'],
      );
    });

    test('keeps resolved media URLs and ignores fallback when present', () {
      expect(
        FeedRepository.mergeResolvedMediaUrls(
          const ['https://example.com/one.jpg', 'https://example.com/two.jpg'],
          'https://example.com/legacy.jpg',
        ),
        ['https://example.com/one.jpg', 'https://example.com/two.jpg'],
      );
    });

    test('returns an empty list when neither media nor fallback exists', () {
      expect(
        FeedRepository.mergeResolvedMediaUrls(const [], null),
        isEmpty,
      );
    });
  });

  group('FeedRepository.fallbackMediaPathForPost', () {
    test('uses playable media URL instead of thumbnail for video posts', () {
      expect(
        FeedRepository.fallbackMediaPathForPost(
          contentType: 'short_video',
          thumbnailPath: 'user-1/thumbnail.jpg',
          mediaPath: 'user-1/video.mp4',
        ),
        'user-1/video.mp4',
      );
    });

    test('uses thumbnail as the fallback cover for image posts', () {
      expect(
        FeedRepository.fallbackMediaPathForPost(
          contentType: 'image_text',
          thumbnailPath: 'user-1/cover.jpg',
          mediaPath: 'user-1/original.jpg',
        ),
        'user-1/cover.jpg',
      );
    });

    test('falls back to media path when thumbnail is absent', () {
      expect(
        FeedRepository.fallbackMediaPathForPost(
          contentType: 'image_text',
          thumbnailPath: null,
          mediaPath: 'user-1/image.jpg',
        ),
        'user-1/image.jpg',
      );
    });
  });

  group('PostEngagementCounts.fromMap', () {
    test('maps database-maintained counters', () {
      final counts = PostEngagementCounts.fromMap({
        'like_count': 12,
        'comment_count': 4,
      });
      expect(counts.likeCount, 12);
      expect(counts.commentCount, 4);
    });

    test('normalizes numeric values and missing counters', () {
      final counts = PostEngagementCounts.fromMap({'like_count': 3.0});
      expect(counts.likeCount, 3);
      expect(counts.commentCount, 0);
    });

    test('normalizes numeric values from the post row', () {
      final post = FeedPost.fromMap({
        'id': 'post-numeric',
        'author_id': 'user-1',
        'like_count': 7.0,
        'comment_count': 2.0,
        'created_at': '2026-12-16T08:00:00.000Z',
      });

      expect(post.likeCount, 7);
      expect(post.commentCount, 2);
    });
  });

  group('FeedPost.fromMap', () {
    test('maps a post and its joined public author profile', () {
      final post = FeedPost.fromMap({
        'id': 'post-1',
        'author_id': 'user-1',
        'content_type': 'image_text',
        'title': 'A public post',
        'description': 'A short description',
        'like_count': 12,
        'comment_count': 3,
        'created_at': '2026-12-12T10:00:00.000Z',
        'author': {
          'username': 'creator',
          'display_name': 'Creator',
          'avatar_url': 'https://example.com/avatar.png',
        },
      }, resolvedMediaUrl: 'https://example.com/media.png');

      expect(post.id, 'post-1');
      expect(post.authorId, 'user-1');
      expect(post.contentType, 'image_text');
      expect(post.authorName, 'Creator');
      expect(post.username, 'creator');
      expect(post.likeCount, 12);
      expect(post.commentCount, 3);
      expect(post.mediaUrl, 'https://example.com/media.png');
      expect(post.createdAt.toUtc(), DateTime.utc(2026, 12, 12, 10));
    });

    test('keeps the ordered media URLs for image collections', () {
      final post = FeedPost.fromMap({
        'id': 'post-3',
        'author_id': 'user-3',
        'content_type': 'image_text',
        'created_at': '2026-12-16T08:00:00.000Z',
      },
          resolvedMediaUrl: 'https://example.com/one.jpg',
          resolvedMediaUrls: [
            'https://example.com/one.jpg',
            'https://example.com/two.jpg',
            'https://example.com/three.jpg',
          ]);

      expect(post.mediaUrl, 'https://example.com/one.jpg');
      expect(post.mediaUrls, [
        'https://example.com/one.jpg',
        'https://example.com/two.jpg',
        'https://example.com/three.jpg',
      ]);
    });

    test('keeps video thumbnail separate from playable media URL', () {
      final post = FeedPost.fromMap({
        'id': 'video-1',
        'author_id': 'user-1',
        'content_type': 'video',
        'created_at': '2026-12-16T08:00:00.000Z',
      },
          resolvedMediaUrl: 'https://example.com/video.mp4',
          resolvedMediaUrls: ['https://example.com/video.mp4'],
          resolvedThumbnailUrl: 'https://example.com/thumbnail.jpg');

      expect(post.mediaUrl, 'https://example.com/video.mp4');
      expect(post.mediaUrls, ['https://example.com/video.mp4']);
      expect(post.thumbnailUrl, 'https://example.com/thumbnail.jpg');
    });

    test('maps independent audio posts without treating audio as an image', () {
      final post = FeedPost.fromMap({
        'id': 'audio-1',
        'author_id': 'user-1',
        'content_type': 'audio',
        'title': 'Podcast episode',
        'created_at': '2026-12-16T08:00:00.000Z',
      }, resolvedMediaUrl: 'https://example.com/episode.mp3');

      expect(post.contentType, 'audio');
      expect(post.mediaUrl, 'https://example.com/episode.mp3');
      expect(post.mediaUrls, ['https://example.com/episode.mp3']);
    });

    test('uses safe defaults when optional author fields are absent', () {
      final post = FeedPost.fromMap({
        'id': 'post-2',
        'author_id': 'user-2',
        'created_at': 'not-a-date',
      });

      expect(post.contentType, 'text');
      expect(post.title, isEmpty);
      expect(post.authorName, 'LikeDo');
      expect(post.username, isEmpty);
      expect(post.avatarUrl, isNull);
      expect(post.mediaUrl, isNull);
      expect(post.likeCount, 0);
      expect(post.commentCount, 0);
      expect(post.createdAt, DateTime.fromMillisecondsSinceEpoch(0));
    });
  });
}
