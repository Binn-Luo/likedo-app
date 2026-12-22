import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/shop/presentation/order_status_labels.dart';

void main() {
  group('orderStatusLabel', () {
    test('translates known order states', () {
      expect(orderStatusLabel('pending_payment', isZh: true), '待付款');
      expect(orderStatusLabel('partially_refunded', isZh: false), 'Partially refunded');
    });

    test('preserves unknown states for diagnostics and forward compatibility', () {
      expect(orderStatusLabel('new_provider_state', isZh: true), 'new_provider_state');
    });
  });

  group('shipmentStatusLabel', () {
    test('translates shipment states in both locales', () {
      expect(shipmentStatusLabel('preparing', isZh: true), '备货中');
      expect(shipmentStatusLabel('exception', isZh: false), 'Shipment exception');
    });

    test('preserves unknown shipment states', () {
      expect(shipmentStatusLabel('carrier_hold', isZh: false), 'carrier_hold');
    });
  });

  group('refundStatusLabel', () {
    test('translates refund lifecycle states in both locales', () {
      expect(refundStatusLabel('requested', isZh: true), '已申请');
      expect(refundStatusLabel('succeeded', isZh: false), 'Refunded');
      expect(refundStatusLabel('rejected', isZh: true), '已拒绝');
    });

    test('preserves unknown refund states', () {
      expect(refundStatusLabel('under_manual_review', isZh: true), 'under_manual_review');
    });
  });
}
