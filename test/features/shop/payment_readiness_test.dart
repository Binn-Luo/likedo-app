import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/shop/data/payment_readiness.dart';

void main() {
  group('requireLocalPaymentIntentReady', () {
    test('rejects HTTP 202 style local intent when payment_ready is false', () {
      expect(
        () => requireLocalPaymentIntentReady({
          'payment_intent': {'payment_intent_id': 'local-intent'},
          'payment_ready': false,
          'reason': 'PAYMENT_PROVIDER_NOT_CONFIGURED',
        }),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'PAYMENT_NOT_READY',
        )),
      );
    });

    test('rejects a malformed ready response without an intent ID', () {
      expect(
        () => requireLocalPaymentIntentReady({
          'payment_ready': true,
          'payment_intent': {'payment_intent_id': ' '},
        }),
        throwsA(isA<StateError>()),
      );
    });

    test('returns a valid local intent only when explicitly ready', () {
      expect(
        requireLocalPaymentIntentReady({
          'payment_ready': true,
          'payment_intent': {'payment_intent_id': 'local-intent'},
        })['payment_intent_id'],
        'local-intent',
      );
    });
  });

  group('requireAirwallexPaymentReady', () {
    final ready = <String, dynamic>{
      'payment_ready': true,
      'provider': 'airwallex',
      'payment_intent_id': 'pi_sandbox_123',
      'client_secret': 'sandbox_secret',
      'amount': 12.50,
      'currency': 'USD',
    };

    test('accepts a complete server-confirmed payment session', () {
      expect(
        requireAirwallexPaymentReady(ready)['payment_intent_id'],
        'pi_sandbox_123',
      );
    });

    test('rejects a finalized quote without payment readiness', () {
      expect(
        () => requireAirwallexPaymentReady({
          'pricing_finalized': true,
          'payment_ready': false,
          'next_step': 'PAYMENT_PROVIDER_NOT_CONFIGURED',
        }),
        throwsA(isA<StateError>()),
      );
    });

    test('rejects incomplete or malformed provider credentials', () {
      expect(
        () => requireAirwallexPaymentReady({...ready, 'client_secret': ' '}),
        throwsA(isA<StateError>()),
      );
      expect(
        () => requireAirwallexPaymentReady({...ready, 'amount': 0}),
        throwsA(isA<StateError>()),
      );
      expect(
        () => requireAirwallexPaymentReady({...ready, 'provider': 'unknown'}),
        throwsA(isA<StateError>()),
      );
    });
  });
}
