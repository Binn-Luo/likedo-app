import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/auth/auth_service.dart';

import '../features/home/presentation/home_screen.dart';
import '../features/home/presentation/search_screen.dart';
import '../features/home/presentation/post_detail_screen.dart';
import '../features/shorts/presentation/shorts_screen.dart';
import '../features/create/presentation/create_screen.dart';
import '../features/create/presentation/create_collection_screen.dart';
import '../features/create/presentation/collection_detail_screen.dart';
import '../features/messages/presentation/messages_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/profile/presentation/public_profile_screen.dart';
import '../features/profile/presentation/watch_history_screen.dart';
import '../features/shop/presentation/shop_screen.dart';
import '../features/shop/presentation/cart_screen.dart';
import '../features/shop/presentation/checkout_screen.dart';
import '../features/shop/presentation/orders_screen.dart';
import '../features/shop/presentation/product_detail_screen.dart';
import '../features/shop/presentation/addresses_screen.dart';
import '../features/shop/presentation/seller_products_screen.dart';
import '../features/shop/presentation/seller_variants_screen.dart';
import '../features/shop/presentation/seller_orders_screen.dart';
import '../features/shop/presentation/after_sales_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/profile/presentation/all_features_screen.dart';
import '../features/profile/presentation/privacy_security_screen.dart';
import '../features/auth/presentation/reset_password_screen.dart';
import 'main_shell.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();
final _homeNavigatorKey = GlobalKey<NavigatorState>();
final _shortsNavigatorKey = GlobalKey<NavigatorState>();
final _createNavigatorKey = GlobalKey<NavigatorState>();
final _messagesNavigatorKey = GlobalKey<NavigatorState>();
final _profileNavigatorKey = GlobalKey<NavigatorState>();

/// Keeps all public routes available to guests. Only password-recovery
/// callbacks are routed to the dedicated password reset screen.
String? authRouteRedirect({
  required bool passwordRecoveryPending,
  required String matchedLocation,
}) {
  if (passwordRecoveryPending && matchedLocation != '/reset-password') {
    return '/reset-password';
  }
  if (!passwordRecoveryPending && matchedLocation == '/reset-password') {
    return '/home';
  }
  return null;
}

final appRouter = GoRouter(
  navigatorKey: _rootNavigatorKey,
  refreshListenable: AuthService.instance,
  redirect: (context, state) => authRouteRedirect(
    passwordRecoveryPending: AuthService.instance.isPasswordRecoveryPending,
    matchedLocation: state.matchedLocation,
  ),
  initialLocation: '/home',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) =>
          MainShell(navigationShell: navigationShell),
      branches: [
        StatefulShellBranch(
          navigatorKey: _homeNavigatorKey,
          routes: [
            GoRoute(
              path: '/home',
              builder: (context, state) => const HomeScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: _shortsNavigatorKey,
          routes: [
            GoRoute(
              path: '/shorts',
              builder: (context, state) => const ShortsScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: _createNavigatorKey,
          routes: [
            GoRoute(
              path: '/create',
              builder: (context, state) => const CreateScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: _messagesNavigatorKey,
          routes: [
            GoRoute(
              path: '/messages',
              builder: (context, state) => const MessagesScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: _profileNavigatorKey,
          routes: [
            GoRoute(
              path: '/profile',
              builder: (context, state) => const ProfileScreen(),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/users/:userId',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) {
        final userId = state.pathParameters['userId']!;
        if (AuthService.instance.currentUser?.id == userId) {
          return _cupertinoPage(state, const ProfileScreen());
        }
        return _cupertinoPage(state, PublicProfileScreen(userId: userId));
      },
    ),
    GoRoute(
      path: '/posts/:postId',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) => _cupertinoPage(
        state,
        PostDetailScreen(postId: state.pathParameters['postId']!),
      ),
    ),
    GoRoute(
      path: '/collections/create',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) => _cupertinoPage(state, const CreateCollectionScreen()),
    ),
    GoRoute(
      path: '/collections/:collectionId/edit',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) => _cupertinoPage(
        state,
        CreateCollectionScreen(collectionId: state.pathParameters['collectionId']!),
      ),
    ),
    GoRoute(
      path: '/collections/:collectionId',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) => _cupertinoPage(
        state,
        CollectionDetailScreen(collectionId: state.pathParameters['collectionId']!),
      ),
    ),
    GoRoute(
      path: '/shop/seller/:productId/variants',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) => _cupertinoPage(
        state,
        SellerVariantsScreen(productId: state.pathParameters['productId']!),
      ),
    ),
    GoRoute(
      path: '/shop/seller/after-sales',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) => _cupertinoPage(
        state,
        const AfterSalesScreen(sellerMode: true),
      ),
    ),
    GoRoute(
      path: '/after-sales',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) =>
          _cupertinoPage(state, const AfterSalesScreen()),
    ),
    GoRoute(
      path: '/shop/seller/orders',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) =>
          _cupertinoPage(state, const SellerOrdersScreen()),
    ),
    GoRoute(
      path: '/shop/seller',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) =>
          _cupertinoPage(state, const SellerProductsScreen()),
    ),
    GoRoute(
      path: '/addresses',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) =>
          _cupertinoPage(state, const AddressesScreen()),
    ),
    GoRoute(
      path: '/orders',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) =>
          _cupertinoPage(state, const OrdersScreen()),
    ),
    GoRoute(
      path: '/shop',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) =>
          _cupertinoPage(state, const ShopScreen()),
      routes: [
        GoRoute(
          path: 'product/:productId',
          pageBuilder: (context, state) => _cupertinoPage(
            state,
            ProductDetailScreen(productId: state.pathParameters['productId']!),
          ),
        ),
        GoRoute(
          path: 'cart',
          pageBuilder: (context, state) =>
              _cupertinoPage(state, const CartScreen()),
        ),
        GoRoute(
          path: 'checkout',
          pageBuilder: (context, state) =>
              _cupertinoPage(state, const CheckoutScreen()),
        ),
      ],
    ),
    GoRoute(
      path: '/search',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) =>
          _cupertinoPage(state, const SearchScreen()),
    ),
    GoRoute(
      path: '/reset-password',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) =>
          _cupertinoPage(state, const ResetPasswordScreen()),
    ),
    GoRoute(
      path: '/privacy-security',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) =>
          _cupertinoPage(state, const PrivacySecurityScreen()),
    ),
    GoRoute(
      path: '/features',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) =>
          _cupertinoPage(state, const AllFeaturesScreen()),
    ),
    GoRoute(
      path: '/history',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) =>
          _cupertinoPage(state, const WatchHistoryScreen()),
    ),
    GoRoute(
      path: '/settings',
      parentNavigatorKey: _rootNavigatorKey,
      pageBuilder: (context, state) =>
          _cupertinoPage(state, const SettingsScreen()),
    ),
  ],
);


/// Detail routes use CupertinoPage so iOS users get the native leading-edge
/// swipe-to-pop gesture. Android continues to use the system back navigation.
Page<void> _cupertinoPage(GoRouterState state, Widget child) {
  return CupertinoPage<void>(key: state.pageKey, child: child);
}
