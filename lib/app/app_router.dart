import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/home/presentation/home_screen.dart';
import '../features/home/presentation/search_screen.dart';
import '../features/shorts/presentation/shorts_screen.dart';
import '../features/create/presentation/create_screen.dart';
import '../features/messages/presentation/messages_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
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
import 'main_shell.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();
final _homeNavigatorKey = GlobalKey<NavigatorState>();
final _shortsNavigatorKey = GlobalKey<NavigatorState>();
final _createNavigatorKey = GlobalKey<NavigatorState>();
final _messagesNavigatorKey = GlobalKey<NavigatorState>();
final _profileNavigatorKey = GlobalKey<NavigatorState>();

final appRouter = GoRouter(
  navigatorKey: _rootNavigatorKey,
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
      path: '/shop/seller/:productId/variants',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => SellerVariantsScreen(productId: state.pathParameters['productId']!),
    ),
    GoRoute(
      path: '/shop/seller/after-sales',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const AfterSalesScreen(sellerMode: true),
    ),
    GoRoute(
      path: '/after-sales',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const AfterSalesScreen(),
    ),
    GoRoute(
      path: '/shop/seller/orders',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const SellerOrdersScreen(),
    ),
    GoRoute(
      path: '/shop/seller',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const SellerProductsScreen(),
    ),
    GoRoute(
      path: '/addresses',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const AddressesScreen(),
    ),
    GoRoute(
      path: '/orders',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const OrdersScreen(),
    ),
    GoRoute(
      path: '/shop',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const ShopScreen(),
      routes: [
        GoRoute(
          path: 'product/:productId',
          builder: (context, state) => ProductDetailScreen(productId: state.pathParameters['productId']!),
        ),
        GoRoute(
          path: 'cart',
          builder: (context, state) => const CartScreen(),
        ),
        GoRoute(
          path: 'checkout',
          builder: (context, state) => const CheckoutScreen(),
        ),
      ],
    ),
    GoRoute(
      path: '/search',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const SearchScreen(),
    ),
    GoRoute(
      path: '/settings',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const SettingsScreen(),
    ),
  ],
);
