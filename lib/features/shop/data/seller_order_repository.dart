import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/auth/auth_service.dart';

class SellerOrderRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Future<List<Map<String, dynamic>>> fetchMine() async {
    final session = AuthService.instance.sessionSnapshot;
    if (session.userId == null) throw StateError('Sign in required');
    _ensureCurrentSession(session);
    final response = await _client.functions.invoke(
      'seller-orders',
      body: {'action': 'list'},
    );
    _ensureCurrentSession(session);
    if (response.status < 200 || response.status >= 300) {
      throw StateError('SELLER_ORDERS_LOAD_FAILED');
    }
    final payload = response.data;
    if (payload is! Map || payload['orders'] is! List) return [];
    return (payload['orders'] as List)
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  Future<void> markProcessing(String orderId) async {
    await _invoke({
      'action': 'mark_processing',
      'order_id': orderId,
    });
  }

  Future<void> markShipped({
    required String orderId,
    required String carrier,
    required String trackingNumber,
  }) async {
    await _invoke({
      'action': 'mark_shipped',
      'order_id': orderId,
      'carrier': carrier,
      'tracking_number': trackingNumber,
    });
  }

  Future<void> _invoke(Map<String, dynamic> body) async {
    final session = AuthService.instance.sessionSnapshot;
    if (session.userId == null) throw StateError('Sign in required');
    _ensureCurrentSession(session);
    final response = await _client.functions.invoke('seller-orders', body: body);
    _ensureCurrentSession(session);
    if (response.status < 200 || response.status >= 300) {
      final payload = response.data;
      throw StateError(payload is Map
          ? (payload['error']?.toString() ?? 'SELLER_ORDER_UPDATE_FAILED')
          : 'SELLER_ORDER_UPDATE_FAILED');
    }
  }

  void _ensureCurrentSession(AuthSessionSnapshot session) {
    if (!AuthService.instance.isCurrentSession(session)) {
      throw StateError('The signed-in account changed. Please retry.');
    }
  }
}
