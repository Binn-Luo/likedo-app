import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/core/auth/auth_service.dart';

void main() {
  group('AuthSessionSnapshot', () {
    test('accepts only the same signed-in user and revision', () {
      const snapshot = AuthSessionSnapshot(userId: 'account-a', revision: 4);

      expect(snapshot.matches(currentUserId: 'account-a', currentRevision: 4), isTrue);
      expect(snapshot.matches(currentUserId: 'account-b', currentRevision: 4), isFalse);
      expect(snapshot.matches(currentUserId: 'account-a', currentRevision: 5), isFalse);
      expect(snapshot.matches(currentUserId: null, currentRevision: 5), isFalse);
    });

    test('never treats a guest snapshot as an authenticated session', () {
      const snapshot = AuthSessionSnapshot(userId: null, revision: 0);

      expect(snapshot.matches(currentUserId: null, currentRevision: 0), isFalse);
      expect(snapshot.matchesIdentity(currentUserId: null, currentRevision: 0), isTrue);
      expect(snapshot.matchesIdentity(currentUserId: 'account-a', currentRevision: 1), isFalse);
      expect(snapshot.matches(currentUserId: 'account-a', currentRevision: 1), isFalse);
    });

    test('rejects stale A work after A to B to A account switching', () {
      const originalA = AuthSessionSnapshot(userId: 'account-a', revision: 7);

      // The same user ID is not enough: the revision changes on every
      // identity transition, including a later sign-in to the original user.
      expect(originalA.matches(currentUserId: 'account-a', currentRevision: 9), isFalse);
    });
  });

  group('AuthSessionChange', () {
    test('describes sign-out and account-switch transitions', () {
      const signedOut = AuthSessionChange(
        previousUserId: 'account-a',
        currentUserId: null,
        revision: 8,
      );
      const switched = AuthSessionChange(
        previousUserId: 'account-a',
        currentUserId: 'account-b',
        revision: 9,
      );

      expect(signedOut.signedOut, isTrue);
      expect(signedOut.signedIn, isFalse);
      expect(switched.signedOut, isFalse);
      expect(switched.signedIn, isTrue);
    });
  });
}
