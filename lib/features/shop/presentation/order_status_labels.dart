/// Localized labels for order, shipment, and refund lifecycle states.
class OrderStatusLabels {
  OrderStatusLabels._();

  static const _orderZh = {
    'pending_payment': '待付款',
    'paid': '已付款',
    'processing': '处理中',
    'shipped': '已发货',
    'delivered': '已送达',
    'cancelled': '已取消',
    'partially_refunded': '部分退款',
    'refunded': '已退款',
    'disputed': '争议处理中',
  };

  static const _orderEn = {
    'pending_payment': 'Awaiting payment',
    'paid': 'Paid',
    'processing': 'Processing',
    'shipped': 'Shipped',
    'delivered': 'Delivered',
    'cancelled': 'Cancelled',
    'partially_refunded': 'Partially refunded',
    'refunded': 'Refunded',
    'disputed': 'Disputed',
  };

  static const _shipmentZh = {
    'preparing': '备货中',
    'shipped': '已发货',
    'delivered': '已送达',
    'exception': '物流异常',
  };

  static const _shipmentEn = {
    'preparing': 'Preparing',
    'shipped': 'Shipped',
    'delivered': 'Delivered',
    'exception': 'Shipment exception',
  };

  static const _refundZh = {
    'requested': '已申请',
    'approved': '已批准',
    'processing': '处理中',
    'succeeded': '退款成功',
    'failed': '退款失败',
    'cancelled': '已取消',
    'rejected': '已拒绝',
  };

  static const _refundEn = {
    'requested': 'Requested',
    'approved': 'Approved',
    'processing': 'Processing',
    'succeeded': 'Refunded',
    'failed': 'Failed',
    'cancelled': 'Cancelled',
    'rejected': 'Rejected',
  };

  static String order(String status, {required bool zh}) =>
      (zh ? _orderZh : _orderEn)[status] ?? status;

  static String shipment(String status, {required bool zh}) =>
      (zh ? _shipmentZh : _shipmentEn)[status] ?? status;

  static String refund(String status, {required bool zh}) =>
      (zh ? _refundZh : _refundEn)[status] ?? status;
}
