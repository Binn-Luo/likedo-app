/// Validates the trusted server response before a native payment session is built.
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
