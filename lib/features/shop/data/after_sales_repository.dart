import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/auth/auth_service.dart';

class AfterSalesRepository {
  SupabaseClient get _client => Supabase.instance.client;
  AuthService get _auth => AuthService.instance;

  AuthSessionSnapshot _requireSession() {
    final snapshot = _auth.sessionSnapshot;
    if (snapshot.userId == null) throw StateError('Sign in required');
    return snapshot;
  }

  void _ensureCurrent(AuthSessionSnapshot snapshot) {
    if (!_auth.isCurrentSession(snapshot)) throw StateError('AUTH_SESSION_CHANGED');
  }

  Future<List<Map<String, dynamic>>> fetchCustomerRequests() async {
    final session = _requireSession();
    _ensureCurrent(session);
    final response = await _client.functions.invoke(
      'order-after-sales',
      body: {'action': 'customer_list'},
    );

    _ensureCurrent(session);
    if (response.status < 200 || response.status >= 300) {
      throw StateError('AFTER_SALES_QUERY_FAILED');
    }
    final payload = response.data;
    if (payload is! Map || payload['requests'] is! List) return [];
    return (payload['requests'] as List)
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> createRequest({
    required String orderItemId,
    required int quantity,
    required String reasonCode,
    String? details,
  }) async {
    final session = _requireSession();
    _ensureCurrent(session);
    final response = await _client.functions.invoke(
      'order-after-sales',
      body: {
        'action': 'create_request',
        'order_item_id': orderItemId,
        'quantity': quantity,
        'reason_code': reasonCode,
        'reason_details': details,
      },
    );

    _ensureCurrent(session);
    final payload = response.data;
    if (response.status < 200 || response.status >= 300) {
      throw StateError(payload is Map
          ? (payload['error']?.toString() ?? 'AFTER_SALES_CREATE_FAILED')
          : 'AFTER_SALES_CREATE_FAILED');
    }
    if (payload is! Map || payload['request'] is! Map) {
      throw StateError('INVALID_AFTER_SALES_RESPONSE');
    }
    return Map<String, dynamic>.from(payload['request'] as Map);
  }

  Future<List<Map<String, dynamic>>> fetchSellerRequests() async {
    final session = _requireSession();
    _ensureCurrent(session);
    final response = await _client.functions.invoke(
      'order-after-sales',
      body: {'action': 'seller_list'},
    );

    _ensureCurrent(session);
    if (response.status < 200 || response.status >= 300) {
      throw StateError('AFTER_SALES_QUERY_FAILED');
    }
    final payload = response.data;
    if (payload is! Map || payload['requests'] is! List) return [];
    return (payload['requests'] as List)
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  Future<void> decideAsSeller({
    required String requestId,
    required bool accept,
    String? responseText,
  }) async {
    final session = _requireSession();
    _ensureCurrent(session);
    final response = await _client.functions.invoke(
      'order-after-sales',
      body: {
        'action': 'seller_decide',
        'request_id': requestId,
        'decision': accept ? 'accept' : 'reject',
        'seller_response': responseText,
      },
    );

    _ensureCurrent(session);
    if (response.status < 200 || response.status >= 300) {
      final payload = response.data;
      throw StateError(payload is Map
          ? (payload['error']?.toString() ?? 'AFTER_SALES_UPDATE_FAILED')
          : 'AFTER_SALES_UPDATE_FAILED');
    }
  }
}
