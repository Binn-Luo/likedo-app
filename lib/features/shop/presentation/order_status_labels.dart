/// Localized labels for order, shipment, refund, and after-sales lifecycle states.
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

  static const _afterSalesZh = {
    'submitted': '待商家审核',
    'seller_accepted': '商家已同意',
    'seller_rejected': '商家已拒绝',
    'return_in_transit': '退货运输中',
    'return_received': '商家已收货',
    'approved': '退款已批准',
    'rejected': '申请已拒绝',
    'refund_pending': '退款处理中',
    'refunded': '已退款',
    'closed': '已关闭',
    'cancelled': '已取消',
  };

  static const _afterSalesEn = {
    'submitted': 'Awaiting seller review',
    'seller_accepted': 'Accepted by seller',
    'seller_rejected': 'Rejected by seller',
    'return_in_transit': 'Return in transit',
    'return_received': 'Return received',
    'approved': 'Refund approved',
    'rejected': 'Request rejected',
    'refund_pending': 'Refund pending',
    'refunded': 'Refunded',
    'closed': 'Closed',
    'cancelled': 'Cancelled',
  };

  static String order(String status, {required bool zh}) =>
      (zh ? _orderZh : _orderEn)[status] ?? status;

  static String shipment(String status, {required bool zh}) =>
      (zh ? _shipmentZh : _shipmentEn)[status] ?? status;

  static String refund(String status, {required bool zh}) =>
      (zh ? _refundZh : _refundEn)[status] ?? status;

  static String afterSales(String status, {required bool zh}) =>
      (zh ? _afterSalesZh : _afterSalesEn)[status] ?? status;
}
