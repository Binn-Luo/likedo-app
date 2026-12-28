import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/core/auth/auth_service.dart';
import 'package:likedo/features/shorts/data/shorts_session_guard.dart';

void main() {
  group('canApplyShortsAsyncResult', () {
    test('accepts a result only for the same session and post', () {
      const session = AuthSessionSnapshot(userId: 'account-a', revision: 4);

      expect(
        canApplyShortsAsyncResult(
          expectedSession: session,
          currentSession: session,
          expectedPostId: 'post-1',
          currentPostId: 'post-1',
        ),
        isTrue,
      );
    });

    test('rejects a result after A to B to A even when the user ID matches', () {
      const started = AuthSessionSnapshot(userId: 'account-a', revision: 4);
      const current = AuthSessionSnapshot(userId: 'account-a', revision: 6);

      expect(
        canApplyShortsAsyncResult(
          expectedSession: started,
          currentSession: current,
          expectedPostId: 'post-1',
          currentPostId: 'post-1',
        ),
        isFalse,
      );
    });

    test('rejects a result when the post context changed', () {
      const session = AuthSessionSnapshot(userId: 'account-a', revision: 4);

      expect(
        canApplyShortsAsyncResult(
          expectedSession: session,
          currentSession: session,
          expectedPostId: 'post-1',
          currentPostId: 'post-2',
        ),
        isFalse,
      );
    });

    test('allows public guest reads only within the same guest revision', () {
      const started = AuthSessionSnapshot(userId: null, revision: 2);
      const current = AuthSessionSnapshot(userId: null, revision: 2);

      expect(
        canApplyShortsAsyncResult(
          expectedSession: started,
          currentSession: current,
          expectedPostId: 'post-1',
          currentPostId: 'post-1',
        ),
        isTrue,
      );
      expect(
        canApplyShortsAsyncResult(
          expectedSession: started,
          currentSession: const AuthSessionSnapshot(userId: null, revision: 3),
          expectedPostId: 'post-1',
          currentPostId: 'post-1',
        ),
        isFalse,
      );
    });
  });
}
