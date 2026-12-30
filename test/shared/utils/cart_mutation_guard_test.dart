import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/shared/utils/cart_mutation_guard.dart';

void main() {
  group('CartMutationGuard', () {
    test('prevents overlapping mutations for the same cart item', () {
      final guard = CartMutationGuard();

      final first = guard.begin('cart-item-1');

      expect(first, isNotNull);
      expect(guard.begin('cart-item-1'), isNull);
      expect(guard.begin('cart-item-2'), isNotNull);
    });

    test('allows a new account session to mutate the same item', () {
      final guard = CartMutationGuard();
      final oldSession = guard.begin('cart-item-1')!;

      guard.invalidate();
      final newSession = guard.begin('cart-item-1')!;

      guard.finish('cart-item-1', oldSession);

      expect(guard.isActive('cart-item-1'), isTrue);
      guard.finish('cart-item-1', newSession);
      expect(guard.isActive('cart-item-1'), isFalse);
    });

    test('releases a failed or completed mutation', () {
      final guard = CartMutationGuard();
      final token = guard.begin('cart-item-1')!;

      guard.finish('cart-item-1', token);

      expect(guard.begin('cart-item-1'), isNotNull);
    });

    test('reports active mutations until every item operation finishes', () {
      final guard = CartMutationGuard();
      final first = guard.begin('cart-item-1')!;
      final second = guard.begin('cart-item-2')!;

      expect(guard.hasActiveMutations, isTrue);

      guard.finish('cart-item-1', first);
      expect(guard.hasActiveMutations, isTrue);

      guard.finish('cart-item-2', second);
      expect(guard.hasActiveMutations, isFalse);
    });

    test('clears active mutation state when the account changes', () {
      final guard = CartMutationGuard();
      guard.begin('cart-item-1');

      guard.invalidate();

      expect(guard.hasActiveMutations, isFalse);
    });
  });
}
