String orderStatusLabel(String status, {required bool isZh}) {
  const zh = {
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
  const en = {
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
  return (isZh ? zh : en)[status] ?? status;
}

String shipmentStatusLabel(String status, {required bool isZh}) {
  const zh = {
    'preparing': '备货中',
    'shipped': '已发货',
    'delivered': '已送达',
    'exception': '物流异常',
  };
  const en = {
    'preparing': 'Preparing',
    'shipped': 'Shipped',
    'delivered': 'Delivered',
    'exception': 'Shipment exception',
  };
  return (isZh ? zh : en)[status] ?? status;
}

String refundStatusLabel(String status, {required bool isZh}) {
  const zh = {
    'requested': '已申请',
    'approved': '已批准',
    'processing': '处理中',
    'succeeded': '退款成功',
    'failed': '退款失败',
    'cancelled': '已取消',
    'rejected': '已拒绝',
  };
  const en = {
    'requested': 'Requested',
    'approved': 'Approved',
    'processing': 'Processing',
    'succeeded': 'Refunded',
    'failed': 'Failed',
    'cancelled': 'Cancelled',
    'rejected': 'Rejected',
  };
  return (isZh ? zh : en)[status] ?? status;
}
