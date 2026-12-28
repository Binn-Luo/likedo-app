import '../../../core/auth/auth_service.dart';

/// Guards public Shorts follow-up reads against stale viewer sessions and posts.
bool canApplyShortsAsyncResult({
  required AuthSessionSnapshot expectedSession,
  required AuthSessionSnapshot currentSession,
  required String expectedPostId,
  required String currentPostId,
}) {
  return expectedPostId == currentPostId &&
      expectedSession.matchesIdentity(
        currentUserId: currentSession.userId,
        currentRevision: currentSession.revision,
      );
}
