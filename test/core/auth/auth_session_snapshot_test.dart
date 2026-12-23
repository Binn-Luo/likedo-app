import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/core/auth/auth_service.dart';

void main() {
  group('AuthSessionSnapshot', () {
    test('matches only the same user and session revision', () {
      const original = AuthSessionSnapshot(userId: 'account-a', revision: 4);

      expect(
        original.matches(
          currentUserId: 'account-a',
          currentRevision: 4,
        ),
        isTrue,
      );
      expect(
        original.matches(
          currentUserId: 'account-a',
          currentRevision: 6,
        ),
        isFalse,
        reason: 'Signing out and back into the same account creates a new session.',
      );
      expect(
        original.matches(
          currentUserId: 'account-b',
          currentRevision: 5,
        ),
        isFalse,
      );
    });

    test('guest identity matching also requires the same revision', () {
      const guest = AuthSessionSnapshot(userId: null, revision: 2);

      expect(
        guest.matchesIdentity(currentUserId: null, currentRevision: 2),
        isTrue,
      );
      expect(
        guest.matchesIdentity(currentUserId: null, currentRevision: 3),
        isFalse,
      );
      expect(
        guest.matches(currentUserId: null, currentRevision: 2),
        isFalse,
      );
    });
  });
}
