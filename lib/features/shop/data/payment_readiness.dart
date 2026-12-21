/// Validates the local intent response before contacting a payment provider.
/// A successful HTTP status alone is not proof that payment is ready.
Map<String, dynamic> requireLocalPaymentIntentReady(Map<String, dynamic> payload) {
  final intent = payload['payment_intent'];
  if (payload['payment_ready'] != true || intent is! Map) {
    throw StateError('PAYMENT_NOT_READY');
  }
  final normalized = Map<String, dynamic>.from(intent);
  final intentId = normalized['payment_intent_id'];
  if (intentId is! String || intentId.trim().isEmpty) {
    throw StateError('INVALID_PAYMENT_INTENT_RESPONSE');
  }
  return normalized;
}

/// Validates the trusted provider response before a native payment session is built.
Map<String, dynamic> requireAirwallexPaymentReady(Map<String, dynamic> payload) {
  if (payload['payment_ready'] != true ||
      payload['provider'] != 'airwallex' ||
      payload['payment_intent_id'] is! String ||
      (payload['payment_intent_id'] as String).trim().isEmpty ||
      payload['client_secret'] is! String ||
      (payload['client_secret'] as String).trim().isEmpty ||
      payload['amount'] is! num ||
      (payload['amount'] as num) <= 0 ||
      payload['currency'] is! String ||
      (payload['currency'] as String).trim().isEmpty) {
    throw StateError('PAYMENT_NOT_READY');
  }
  return Map<String, dynamic>.from(payload);
}
