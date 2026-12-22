import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/shop/presentation/order_status_labels.dart';

void main() {
  group('OrderStatusLabels.order', () {
    test('localizes known order states in Chinese and English', () {
      expect(OrderStatusLabels.order('pending_payment', zh: true), '待付款');
      expect(OrderStatusLabels.order('pending_payment', zh: false), 'Awaiting payment');
      expect(OrderStatusLabels.order('partially_refunded', zh: true), '部分退款');
      expect(OrderStatusLabels.order('disputed', zh: false), 'Disputed');
    });

    test('preserves unknown order states', () {
      expect(OrderStatusLabels.order('new_provider_state', zh: true), 'new_provider_state');
    });
  });

  group('OrderStatusLabels.shipment', () {
    test('localizes known shipment states', () {
      expect(OrderStatusLabels.shipment('preparing', zh: true), '备货中');
      expect(OrderStatusLabels.shipment('exception', zh: true), '物流异常');
      expect(OrderStatusLabels.shipment('exception', zh: false), 'Shipment exception');
    });

    test('preserves unknown shipment states', () {
      expect(OrderStatusLabels.shipment('in_transit_customs', zh: false), 'in_transit_customs');
    });
  });

  group('OrderStatusLabels.refund', () {
    test('localizes refund lifecycle states', () {
      expect(OrderStatusLabels.refund('requested', zh: true), '已申请');
      expect(OrderStatusLabels.refund('processing', zh: false), 'Processing');
      expect(OrderStatusLabels.refund('succeeded', zh: true), '退款成功');
      expect(OrderStatusLabels.refund('rejected', zh: false), 'Rejected');
    });

    test('preserves unknown refund states', () {
      expect(OrderStatusLabels.refund('under_manual_review', zh: true), 'under_manual_review');
    });
  });

  group('OrderStatusLabels.afterSales', () {
    test('localizes after-sales states in Chinese and English', () {
      expect(OrderStatusLabels.afterSales('submitted', zh: true), '待商家审核');
      expect(OrderStatusLabels.afterSales('submitted', zh: false), 'Awaiting seller review');
      expect(OrderStatusLabels.afterSales('seller_accepted', zh: true), '商家已同意');
      expect(OrderStatusLabels.afterSales('return_in_transit', zh: false), 'Return in transit');
      expect(OrderStatusLabels.afterSales('refund_pending', zh: true), '退款处理中');
      expect(OrderStatusLabels.afterSales('refunded', zh: false), 'Refunded');
    });

    test('preserves unknown after-sales states', () {
      expect(
        OrderStatusLabels.afterSales('awaiting_carrier_scan', zh: true),
        'awaiting_carrier_scan',
      );
    });
  });
}
