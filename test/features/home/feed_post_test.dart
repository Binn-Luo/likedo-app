import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/home/data/feed_post.dart';
import 'package:likedo/features/home/data/feed_repository.dart';

void main() {
  group('FeedRepository.normalizeMediaReference', () {
    test('trims a media reference before URL or storage resolution', () {
      expect(
        FeedRepository.normalizeMediaReference('  https://example.com/image.jpg  '),
        'https://example.com/image.jpg',
      );
    });

    test('returns null for missing or whitespace-only references', () {
      expect(FeedRepository.normalizeMediaReference(null), isNull);
      expect(FeedRepository.normalizeMediaReference('  \t  '), isNull);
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

    test('trims resolved URLs and discards blank entries', () {
      expect(
        FeedRepository.mergeResolvedMediaUrls(
          const ['  https://example.com/one.jpg  ', ' ', '\t'],
          ' https://example.com/fallback.jpg ',
        ),
        ['https://example.com/one.jpg'],
      );
    });

    test('trims the fallback URL when it is the only available media', () {
      expect(
        FeedRepository.mergeResolvedMediaUrls(
          const [' ', '\t'],
          ' https://example.com/fallback.jpg ',
        ),
        ['https://example.com/fallback.jpg'],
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

    test('trims paths before returning them', () {
      expect(
        FeedRepository.fallbackMediaPathForPost(
          contentType: 'image_text',
          thumbnailPath: '  user-1/cover.jpg  ',
          mediaPath: ' user-1/image.jpg ',
        ),
        'user-1/cover.jpg',
      );
      expect(
        FeedRepository.fallbackMediaPathForPost(
          contentType: 'short_video',
          thumbnailPath: 'user-1/thumbnail.jpg',
          mediaPath: ' user-1/video.mp4 ',
        ),
        'user-1/video.mp4',
      );
    });

    test('does not return blank media paths', () {
      expect(
        FeedRepository.fallbackMediaPathForPost(
          contentType: 'video',
          thumbnailPath: ' ',
          mediaPath: '\t',
        ),
        isNull,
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

    test('accepts numeric strings and safely defaults malformed counters', () {
      final counts = PostEngagementCounts.fromMap({
        'like_count': ' 18 ',
        'comment_count': '2.9',
      });
      expect(counts.likeCount, 18);
      expect(counts.commentCount, 2);

      final malformed = PostEngagementCounts.fromMap({
        'like_count': 'not-a-number',
        'comment_count': {'unexpected': 1},
      });
      expect(malformed.likeCount, 0);
      expect(malformed.commentCount, 0);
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

    test('keeps malformed post counters from breaking feed mapping', () {
      final post = FeedPost.fromMap({
        'id': 'post-malformed-counts',
        'author_id': 'user-1',
        'like_count': 'unknown',
        'comment_count': false,
        'created_at': '2026-12-16T08:00:00.000Z',
      });

      expect(post.likeCount, 0);
      expect(post.commentCount, 0);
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

    test('exposes resolved media collections as immutable lists', () {
      final post = FeedPost.fromMap({
        'id': 'post-immutable-media',
        'author_id': 'user-immutable-media',
        'created_at': '2026-12-16T08:00:00.000Z',
      }, resolvedMediaUrls: [
        'https://example.com/one.jpg',
        'https://example.com/two.jpg',
      ]);

      expect(post.mediaUrls, hasLength(2));
      expect(
        () => post.mediaUrls.add('https://example.com/three.jpg'),
        throwsUnsupportedError,
      );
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

    test('trims display name and username before exposing author fields', () {
      final post = FeedPost.fromMap({
        'id': 'post-author-whitespace',
        'author_id': 'user-author-whitespace',
        'created_at': '2026-12-16T08:00:00.000Z',
        'author': {
          'display_name': '  Creator Name  ',
          'username': '  creator  ',
        },
      });

      expect(post.authorName, 'Creator Name');
      expect(post.username, 'creator');
    });

    test('uses trimmed username when display name contains only whitespace', () {
      final post = FeedPost.fromMap({
        'id': 'post-author-fallback',
        'author_id': 'user-author-fallback',
        'created_at': '2026-12-16T08:00:00.000Z',
        'author': {
          'display_name': '  ',
          'username': '  creator  ',
        },
      });

      expect(post.authorName, 'creator');
      expect(post.username, 'creator');
    });

    test('ignores malformed profile field types without throwing', () {
      final post = FeedPost.fromMap({
        'id': 'post-malformed-author',
        'author_id': 'user-malformed-author',
        'created_at': '2026-12-16T08:00:00.000Z',
        'author': {
          'display_name': 42,
          'username': true,
          'avatar_url': {'unexpected': 'object'},
        },
      });

      expect(post.authorName, 'LikeDo');
      expect(post.username, isEmpty);
      expect(post.avatarUrl, isNull);
    });

    test('trims avatar URL and treats whitespace-only avatar as absent', () {
      final withAvatar = FeedPost.fromMap({
        'id': 'post-avatar-trim',
        'author_id': 'user-avatar-trim',
        'created_at': '2026-12-16T08:00:00.000Z',
        'author': {'avatar_url': '  https://example.com/avatar.png  '},
      });
      final withoutAvatar = FeedPost.fromMap({
        'id': 'post-avatar-blank',
        'author_id': 'user-avatar-blank',
        'created_at': '2026-12-16T08:00:00.000Z',
        'author': {'avatar_url': '  '},
      });

      expect(withAvatar.avatarUrl, 'https://example.com/avatar.png');
      expect(withoutAvatar.avatarUrl, isNull);
    });

    test('falls back safely when joined author relation is not an object', () {
      final post = FeedPost.fromMap({
        'id': 'post-invalid-author-relation',
        'author_id': 'user-invalid-author-relation',
        'created_at': '2026-12-16T08:00:00.000Z',
        'author': [
          {'display_name': 'Should not be read', 'username': 'invalid'},
        ],
      });

      expect(post.authorName, 'LikeDo');
      expect(post.username, isEmpty);
      expect(post.avatarUrl, isNull);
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
