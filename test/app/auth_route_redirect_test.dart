import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/app/app_router.dart';

void main() {
  group('authRouteRedirect', () {
    test('keeps every public main destination available to guests', () {
      const publicRoutes = [
        '/home',
        '/shorts',
        '/create',
        '/messages',
        '/profile',
      ];

      for (final route in publicRoutes) {
        expect(
          authRouteRedirect(
            passwordRecoveryPending: false,
            matchedLocation: route,
          ),
          isNull,
          reason: 'Guest navigation to $route must not be redirected to login.',
        );
      }
    });

    test('does not redirect public detail routes for guests', () {
      expect(
        authRouteRedirect(
          passwordRecoveryPending: false,
          matchedLocation: '/posts/post-123',
        ),
        isNull,
      );
      expect(
        authRouteRedirect(
          passwordRecoveryPending: false,
          matchedLocation: '/users/creator-123',
        ),
        isNull,
      );
    });

    test('forces password recovery onto the reset screen', () {
      for (final route in ['/home', '/shorts', '/messages', '/profile']) {
        expect(
          authRouteRedirect(
            passwordRecoveryPending: true,
            matchedLocation: route,
          ),
          '/reset-password',
        );
      }
    });

    test('keeps the reset screen while password recovery is pending', () {
      expect(
        authRouteRedirect(
          passwordRecoveryPending: true,
          matchedLocation: '/reset-password',
        ),
        isNull,
      );
    });

    test('returns to Home when reset route is opened without recovery state', () {
      expect(
        authRouteRedirect(
          passwordRecoveryPending: false,
          matchedLocation: '/reset-password',
        ),
        '/home',
      );
    });
  });
}
