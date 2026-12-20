import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/shared/utils/async_request_guard.dart';

void main() {
  group('AsyncRequestGuard', () {
    test('a newer request makes an older result stale', () {
      final guard = AsyncRequestGuard();
      final first = guard.begin();
      final second = guard.begin();

      expect(guard.isCurrent(first), isFalse);
      expect(guard.isCurrent(second), isTrue);
    });

    test('auth changes invalidate in-flight requests', () {
      final guard = AsyncRequestGuard();
      final request = guard.begin();

      guard.invalidate();

      expect(guard.isCurrent(request), isFalse);
    });

    test('a request started after invalidation is current', () {
      final guard = AsyncRequestGuard();
      guard.invalidate();
      final request = guard.begin();

      expect(guard.isCurrent(request), isTrue);
    });
  });
}
