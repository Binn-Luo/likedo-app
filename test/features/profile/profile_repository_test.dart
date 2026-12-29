import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/profile/data/profile_repository.dart';

void main() {
  group('ProfileRepository.shouldRemoveStagedAvatar', () {
    test('preserves the avatar currently referenced by the profile', () {
      expect(
        ProfileRepository.shouldRemoveStagedAvatar(
          activeAvatarUrl: 'https://cdn.example/avatar-a.png',
          candidateUrl: 'https://cdn.example/avatar-a.png',
        ),
        isFalse,
      );
    });

    test('allows removal of a staged object not attached to the profile', () {
      expect(
        ProfileRepository.shouldRemoveStagedAvatar(
          activeAvatarUrl: 'https://cdn.example/avatar-a.png',
          candidateUrl: 'https://cdn.example/avatar-b.png',
        ),
        isTrue,
      );
    });

    test('allows removal when the profile has no avatar', () {
      expect(
        ProfileRepository.shouldRemoveStagedAvatar(
          activeAvatarUrl: null,
          candidateUrl: 'https://cdn.example/avatar-b.png',
        ),
        isTrue,
      );
    });
  });

  group('ProfileRepository.clearViewerRelationship', () {
    test('removes viewer-specific relationship flags and preserves public stats', () {
      final stats = {
        'posts': 12,
        'followers': 34,
        'following': 56,
        'likes': 78,
        'viewerFollowsTarget': true,
        'targetFollowsViewer': true,
      };

      final cleared = ProfileRepository.clearViewerRelationship(stats);

      expect(cleared, {
        'posts': 12,
        'followers': 34,
        'following': 56,
        'likes': 78,
      });
      expect(stats['viewerFollowsTarget'], isTrue,
          reason: 'The helper must not mutate the caller-owned map.');
    });

    test('is safe when relationship flags are absent', () {
      expect(
        ProfileRepository.clearViewerRelationship({'followers': 3}),
        {'followers': 3},
      );
    });
  });
}
