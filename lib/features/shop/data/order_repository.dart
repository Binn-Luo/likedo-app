import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/config/app_config.dart';
import 'payment_readiness.dart';

class OrderRepository {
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

  Future<List<Map<String, dynamic>>> fetchMyOrders() async {
    if (!AppConfig.supabaseConfigured) return [];
    final session = _requireSession();
    final userId = session.userId!;
    final rows = await _client
        .from('orders')
        .select('id,order_number,currency,subtotal,tax_total,shipping_total,discount_total,grand_total,order_status,placed_at,pricing_status,reservation_expires_at,reservation_released_at,cancellation_reason,order_shipments(id,carrier,tracking_number,shipment_status,shipped_at,delivered_at),order_items(id,product_title_snapshot,variant_title_snapshot,sku_snapshot,quantity,unit_price,line_total),payment_transactions(id,amount,currency,payment_status,verified_at),refund_records(id,amount,currency,refund_status,reason_code,created_at)')
        .eq('customer_id', userId)
        .order('placed_at', ascending: false)
        .limit(50);
    _ensureCurrent(session);
    return rows;
  }

  Future<List<Map<String, dynamic>>> createCheckoutOrders({
    required String addressId,
    required String idempotencyKey,
  }) async {
    final session = _requireSession();
    _ensureCurrent(session);
    final response = await _client.functions.invoke(
      'checkout-create-order',
      body: {'address_id': addressId, 'idempotency_key': idempotencyKey},
    );

    _ensureCurrent(session);
    final payload = response.data;
    if (response.status < 200 || response.status >= 300) {
      throw StateError(payload is Map ? (payload['error']?.toString() ?? 'CHECKOUT_FAILED') : 'CHECKOUT_FAILED');
    }
    if (payload is! Map || payload['orders'] is! List) {
      throw StateError('INVALID_CHECKOUT_RESPONSE');
    }
    return (payload['orders'] as List)
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> finalizeOrderPricing({required String orderId}) async {
    final session = _requireSession();
    _ensureCurrent(session);
    final response = await _client.functions.invoke(
      'order-finalize-pricing',
      body: {'order_id': orderId},
    );

    _ensureCurrent(session);
    final payload = response.data;
    if (response.status < 200 || response.status >= 300) {
      throw StateError(payload is Map ? (payload['error']?.toString() ?? 'ORDER_PRICING_FAILED') : 'ORDER_PRICING_FAILED');
    }
    if (payload is! Map || payload['quote'] is! Map) {
      throw StateError('INVALID_ORDER_PRICING_RESPONSE');
    }
    return Map<String, dynamic>.from(payload['quote'] as Map);
  }

  /// A local intent is not necessarily payable. Only an explicit ready response
  /// may proceed to the Airwallex provider endpoint.
  Future<Map<String, dynamic>> createAirwallexPaymentIntent({
    required String orderId,
    required String idempotencyKey,
  }) async {
    final session = _requireSession();
    _ensureCurrent(session);
    final intentResponse = await _client.functions.invoke(
      'payment-intent-create',
      body: {'order_id': orderId, 'idempotency_key': idempotencyKey},
    );

    _ensureCurrent(session);
    final intentPayload = intentResponse.data;
    if (intentResponse.status < 200 || intentResponse.status >= 300) {
      throw StateError(intentPayload is Map ? (intentPayload['error']?.toString() ?? 'PAYMENT_INTENT_CREATE_FAILED') : 'PAYMENT_INTENT_CREATE_FAILED');
    }
    if (intentPayload is! Map) {
      throw StateError('INVALID_PAYMENT_INTENT_RESPONSE');
    }
    // In particular, HTTP 202 with payment_ready:false stops here. Do not
    // contact the provider and do not construct a native payment session.
    final localIntent = requireLocalPaymentIntentReady(
      Map<String, dynamic>.from(intentPayload),
    );
    final paymentIntentId = localIntent['payment_intent_id'] as String;

    final session = _requireSession();
    _ensureCurrent(session);
    final providerResponse = await _client.functions.invoke(
      'airwallex-payment-intent-create',
      body: {'payment_intent_id': paymentIntentId},
    );

    _ensureCurrent(session);
    final providerPayload = providerResponse.data;
    if (providerResponse.status < 200 || providerResponse.status >= 300) {
      throw StateError(providerPayload is Map ? (providerPayload['error']?.toString() ?? 'AIRWALLEX_CHECKOUT_FAILED') : 'AIRWALLEX_CHECKOUT_FAILED');
    }
    if (providerPayload is! Map) {
      throw StateError('INVALID_AIRWALLEX_CHECKOUT_RESPONSE');
    }
    return requireAirwallexPaymentReady(
      Map<String, dynamic>.from(providerPayload),
    );
  }

  Future<Map<String, dynamic>> requestRefund({
    required String orderId,
    required String paymentTransactionId,
    required num amount,
    required String reasonCode,
    required String idempotencyKey,
  }) async {
    final session = _requireSession();
    _ensureCurrent(session);
    final response = await _client.functions.invoke(
      'customer-request-refund',
      body: {
        'order_id': orderId,
        'payment_transaction_id': paymentTransactionId,
        'amount': amount,
        'reason_code': reasonCode,
        'idempotency_key': idempotencyKey,
      },
    );

    _ensureCurrent(session);
    final payload = response.data;
    if (response.status < 200 || response.status >= 300) {
      throw StateError(payload is Map ? (payload['error']?.toString() ?? 'REFUND_REQUEST_FAILED') : 'REFUND_REQUEST_FAILED');
    }
    if (payload is! Map || payload['refund'] is! Map) {
      throw StateError('INVALID_REFUND_RESPONSE');
    }
    return Map<String, dynamic>.from(payload['refund'] as Map);
  }

  Future<bool> cancelOrder(String orderId) async {
    final session = _requireSession();
    _ensureCurrent(session);
    final response = await _client.functions.invoke(
      'checkout-cancel-order',
      body: {'order_id': orderId},
    );

    _ensureCurrent(session);
    final payload = response.data;
    if (response.status < 200 || response.status >= 300) {
      throw StateError(payload is Map ? (payload['error']?.toString() ?? 'CANCELLATION_FAILED') : 'CANCELLATION_FAILED');
    }
    return payload is Map && payload['cancelled'] == true;
  }
}
