import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/l10n/app_strings.dart';
import '../data/order_repository.dart';
import '../data/after_sales_repository.dart';
import '../../../shared/utils/currency_format.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});
  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  final _repository = OrderRepository();
  late Future<List<Map<String, dynamic>>> _future;
  final Set<String> _cancelling = {};
  final Map<String, String> _refundIdempotencyKeys = {};
  int _requestGeneration = 0;
  String? _activeUserId;

  @override
  void initState() {
    super.initState();
    _activeUserId = AuthService.instance.currentUser?.id;
    AuthService.instance.addListener(_handleAuthChanged);
    _future = _loadOrders();
  }

  void _handleAuthChanged() {
    final nextUserId = AuthService.instance.currentUser?.id;
    if (nextUserId == _activeUserId) return;
    _activeUserId = nextUserId;
    _requestGeneration++;
    _cancelling.clear();
    _refundIdempotencyKeys.clear();
    if (!mounted) return;
    setState(() => _future = _loadOrders());
  }

  Future<List<Map<String, dynamic>>> _loadOrders() async {
    final userId = AuthService.instance.currentUser?.id;
    final generation = ++_requestGeneration;
    if (userId == null) return [];
    final rows = await _repository.fetchMyOrders();
    if (!mounted || generation != _requestGeneration ||
        AuthService.instance.currentUser?.id != userId) return [];
    return rows;
  }

  Future<void> _refresh() async {
    final next = _loadOrders();
    setState(() => _future = next);
    await next;
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_handleAuthChanged);
    _requestGeneration++;
    super.dispose();
  }

  String _status(String status, bool zh) {
    const zhMap = {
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
    const enMap = {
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
    return (zh ? zhMap : enMap)[status] ?? status;
  }


  String _shipmentStatus(String status, bool zh) {
    const zhMap = {
      'preparing': '备货中',
      'shipped': '已发货',
      'delivered': '已送达',
      'exception': '物流异常',
    };
    const enMap = {
      'preparing': 'Preparing',
      'shipped': 'Shipped',
      'delivered': 'Delivered',
      'exception': 'Shipment exception',
    };
    return (zh ? zhMap : enMap)[status] ?? status;
  }

  String _refundStatus(String status, bool zh) {
    const zhMap = {
      'requested': '已申请',
      'approved': '已批准',
      'processing': '处理中',
      'succeeded': '退款成功',
      'failed': '退款失败',
      'cancelled': '已取消',
      'rejected': '已拒绝',
    };
    const enMap = {
      'requested': 'Requested',
      'approved': 'Approved',
      'processing': 'Processing',
      'succeeded': 'Refunded',
      'failed': 'Failed',
      'cancelled': 'Cancelled',
      'rejected': 'Rejected',
    };
    return (zh ? zhMap : enMap)[status] ?? status;
  }

  Future<void> _requestRefund(
    Map<String, dynamic> order,
    Map<String, dynamic> payment,
    num remaining,
  ) async {
    final userId = AuthService.instance.currentUser?.id;
    if (userId == null) return;
    final s = AppStrings.of(context);
    final amountController = TextEditingController(text: remaining.toString());
    final reasonController = TextEditingController(text: 'other');
    final values = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(s.isZh ? '申请退款' : 'Request a refund'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: s.isZh ? '退款金额' : 'Refund amount',
                helperText: '${payment['currency']} · ${s.isZh ? '最多可申请' : 'Available'} ${formatCurrencyAmount(remaining, payment['currency']?.toString() ?? '', locale: Localizations.localeOf(context).toString())}',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              maxLength: 80,
              decoration: InputDecoration(labelText: s.isZh ? '退款原因' : 'Reason'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(s.isZh ? '取消' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, [
              amountController.text.trim(),
              reasonController.text.trim(),
            ]),
            child: Text(s.isZh ? '提交申请' : 'Submit request'),
          ),
        ],
      ),
    );
    amountController.dispose();
    reasonController.dispose();
    if (values == null || !mounted || AuthService.instance.currentUser?.id != userId) return;

    final amount = num.tryParse(values[0]);
    final reason = values[1];
    if (amount == null || amount <= 0 || amount > remaining || reason.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.isZh ? '请检查退款金额和原因' : 'Check the refund amount and reason')),
      );
      return;
    }

    final orderId = order['id'] as String;
    final paymentId = payment['id'] as String;
    final requestScope = '$orderId:$paymentId:$amount';
    final idempotencyKey = _refundIdempotencyKeys.putIfAbsent(
      requestScope,
      () => const Uuid().v4(),
    );
    try {
      await _repository.requestRefund(
        orderId: orderId,
        paymentTransactionId: paymentId,
        amount: amount,
        reasonCode: reason,
        idempotencyKey: idempotencyKey,
      );
      _refundIdempotencyKeys.remove(requestScope);
      if (!mounted || AuthService.instance.currentUser?.id != userId) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.isZh
            ? '退款申请已提交，尚未向支付渠道发起退款。'
            : 'Refund request submitted. No provider refund has been issued yet.')),
      );
      await _refresh();
    } catch (error) {
      if (!mounted || AuthService.instance.currentUser?.id != userId) return;
      final raw = error.toString();
      final message = raw.contains('REFUND_AMOUNT_EXCEEDS_REMAINING')
          ? (s.isZh ? '可退款余额已变化，请刷新订单。' : 'Refundable balance changed. Refresh and retry.')
          : raw.contains('PAYMENT_NOT_VERIFIED')
              ? (s.isZh ? '支付尚未完成验证，暂不能申请退款。' : 'Payment is not verified yet.')
              : (s.isZh ? '退款申请失败，请稍后重试。' : 'Could not submit refund request.');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _cancel(Map<String, dynamic> order) async {
    final userId = AuthService.instance.currentUser?.id;
    if (userId == null) return;
    final s = AppStrings.of(context);
    final zh = s.isZh;
    final id = order['id'] as String;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(zh ? '取消订单？' : 'Cancel order?'),
        content: Text(zh
            ? '取消后会释放本订单预留的库存。'
            : 'Cancelling releases the inventory reserved for this order.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(zh ? '返回' : 'Keep order'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(zh ? '确认取消' : 'Cancel order'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || AuthService.instance.currentUser?.id != userId) return;
    setState(() => _cancelling.add(id));
    try {
      final cancelled = await _repository.cancelOrder(id);
      if (!mounted || AuthService.instance.currentUser?.id != userId) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(cancelled
              ? (zh ? '订单已取消，库存已释放' : 'Order cancelled and stock released')
              : (zh ? '订单状态已变化，无法取消' : 'Order status changed; it can no longer be cancelled')),
        ),
      );
      await _refresh();
    } catch (_) {
      if (mounted && AuthService.instance.currentUser?.id == userId) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(zh ? '取消失败，请稍后重试' : 'Could not cancel order')),
        );
      }
    } finally {
      if (mounted && AuthService.instance.currentUser?.id == userId) setState(() => _cancelling.remove(id));
    }
  }

  Future<void> _requestAfterSales(Map<String, dynamic> item) async {
    final userId = AuthService.instance.currentUser?.id;
    if (userId == null) return;
    final zh = AppStrings.of(context).isZh;
    final maxQuantity = (item['quantity'] as num?)?.toInt() ?? 1;
    var selectedQuantity = maxQuantity;
    var reason = 'damaged';
    final details = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(zh ? '申请售后' : 'Request after-sales'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: selectedQuantity,
                  decoration: InputDecoration(labelText: zh ? '申请数量' : 'Quantity'),
                  items: List.generate(maxQuantity, (index) => DropdownMenuItem(
                    value: index + 1,
                    child: Text((index + 1).toString()),
                  )),
                  onChanged: (value) {
                    if (value != null) setDialogState(() => selectedQuantity = value);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: reason,
                  decoration: InputDecoration(labelText: zh ? '申请原因' : 'Reason'),
                  items: [
                    DropdownMenuItem(value: 'damaged', child: Text(zh ? '商品损坏' : 'Damaged item')),
                    DropdownMenuItem(value: 'not_as_described', child: Text(zh ? '与描述不符' : 'Not as described')),
                    DropdownMenuItem(value: 'wrong_item', child: Text(zh ? '发错商品' : 'Wrong item')),
                    DropdownMenuItem(value: 'missing_item', child: Text(zh ? '商品缺失' : 'Missing item')),
                    DropdownMenuItem(value: 'not_received', child: Text(zh ? '未收到商品' : 'Not received')),
                    DropdownMenuItem(value: 'changed_mind', child: Text(zh ? '不再需要' : 'Changed my mind')),
                    DropdownMenuItem(value: 'other', child: Text(zh ? '其他原因' : 'Other')),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => reason = value);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: details,
                  maxLines: 3,
                  maxLength: 1000,
                  decoration: InputDecoration(
                    labelText: zh ? '补充说明（选填）' : 'Details (optional)',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(zh ? '取消' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(zh ? '提交申请' : 'Submit request'),
            ),
          ],
        ),
      ),
    );
    final detailsText = details.text.trim();
    details.dispose();
    if (confirmed != true || !mounted || AuthService.instance.currentUser?.id != userId) return;
    try {
      await AfterSalesRepository().createRequest(
        orderItemId: item['id'] as String,
        quantity: selectedQuantity,
        reasonCode: reason,
        details: detailsText,
      );
      if (!mounted || AuthService.instance.currentUser?.id != userId) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(zh ? '售后申请已提交' : 'After-sales request submitted')),
      );
    } catch (error) {
      if (!mounted || AuthService.instance.currentUser?.id != userId) return;
      final raw = error.toString();
      final message = raw.contains('ACTIVE_REQUEST_EXISTS')
          ? (zh ? '该商品已有正在处理的售后申请。' : 'An active request already exists for this item.')
          : raw.contains('RETURN_QUANTITY_EXCEEDS_REMAINING_PURCHASE')
              ? (zh ? '申请数量超过尚可申请的商品数量，请刷新订单后重试。' : 'The requested quantity exceeds the remaining eligible quantity. Refresh and try again.')
              : (zh ? '提交失败，请稍后重试。' : 'Could not submit the request. Please try again.');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }


  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.isZh ? '我的订单' : 'My orders'),
        actions: [
          IconButton(
            tooltip: s.isZh ? '售后申请记录' : 'After-sales requests',
            onPressed: () => context.push('/after-sales'),
            icon: const Icon(Icons.support_agent_outlined),
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text(s.isZh ? '订单暂时无法加载' : 'Orders could not be loaded'));
          }
          final orders = snapshot.data ?? [];
          if (orders.isEmpty) {
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(children: [
                const SizedBox(height: 150),
                Icon(Icons.receipt_long_outlined, size: 52,
                    color: Theme.of(context).colorScheme.outline),
                const SizedBox(height: 12),
                Center(child: Text(s.isZh ? '还没有订单' : 'No orders yet')),
                Center(child: Text(s.isZh
                    ? '创建订单后，会显示在这里。'
                    : 'Your orders will appear here.')),
              ]),
            );
          }
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: orders.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final order = orders[index];
                final orderId = order['id'] as String;
                final status = order['order_status'] as String? ?? '';
                final items = order['order_items'] as List<dynamic>? ?? [];
                final shipments = order['order_shipments'] as List<dynamic>? ?? [];

                final payments = order['payment_transactions'] as List<dynamic>? ?? [];
                final refunds = order['refund_records'] as List<dynamic>? ?? [];
                Map<String, dynamic>? refundablePayment;
                for (final rawPayment in payments) {
                  final payment = rawPayment as Map<String, dynamic>;
                  if (['succeeded', 'partially_refunded'].contains(payment['payment_status'])
                      && payment['verified_at'] != null) {
                    refundablePayment = payment;
                    break;
                  }
                }
                final reservedRefunds = refunds.where((raw) {
                  final refundStatus = (raw as Map<String, dynamic>)['refund_status'];
                  return ['requested', 'approved', 'processing', 'succeeded'].contains(refundStatus);
                }).fold<num>(0, (sum, raw) =>
                    sum + (((raw as Map<String, dynamic>)['amount'] as num?) ?? 0));
                final refundableBalance = refundablePayment == null
                    ? 0
                    : (((refundablePayment['amount'] as num?) ?? 0) - reservedRefunds);
                final canRequestRefund = refundablePayment != null
                    && refundableBalance > 0
                    && ['paid', 'processing', 'shipped', 'delivered', 'partially_refunded'].contains(status);

                final estimateOnly = order['pricing_status'] == 'estimate_only';
                final canCancel = status == 'pending_payment'
                    && order['reservation_released_at'] == null;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(
                            child: Text(
                              order['order_number'] as String? ?? '',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          Chip(label: Text(_status(status, s.isZh))),
                        ]),
                        const SizedBox(height: 8),
                        ...items.map((raw) {
                          final item = raw as Map<String, dynamic>;
                          final title = item['product_title_snapshot'] as String? ?? '';
                          final variant = item['variant_title_snapshot'] as String?;
                          final sku = item['sku_snapshot'] as String?;
                          final quantity = item['quantity'].toString();
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title
                                      + (variant == null ? '' : ' · ' + variant)
                                      + (sku == null || sku.isEmpty ? '' : ' · SKU ' + sku)
                                      + ' × ' + quantity,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (['paid', 'processing', 'shipped', 'delivered', 'partially_refunded'].contains(status))
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton(
                                      onPressed: () => _requestAfterSales(item),
                                      child: Text(s.isZh ? '申请售后' : 'Request after-sales'),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        }),
                        const Divider(height: 20),
                        Row(children: [
                          Text(s.isZh ? '订单总额' : 'Order total'),
                          const Spacer(),
                          Text(
                            formatCurrencyAmount((order['grand_total'] as num?) ?? 0, order['currency'] as String? ?? '', locale: Localizations.localeOf(context).toString()),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ]),
                        if (shipments.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(s.isZh ? '物流信息' : 'Shipment tracking',
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          ...shipments.map((raw) {
                            final shipment = raw as Map<String, dynamic>;
                            final carrier = shipment['carrier']?.toString() ?? '';
                            final tracking = shipment['tracking_number']?.toString() ?? '';
                            final shipmentStatus = shipment['shipment_status']?.toString() ?? '';
                            return Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text([
                                carrier,
                                tracking,
                                _shipmentStatus(shipmentStatus, s.isZh),
                              ].where((value) => value.isNotEmpty).join(' · ')),
                            );
                          }),
                        ],

                        if (refunds.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(s.isZh ? '退款记录' : 'Refund requests',
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          ...refunds.map((raw) {
                            final refund = raw as Map<String, dynamic>;
                            return Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                '${formatCurrencyAmount((refund['amount'] as num?) ?? 0, refund['currency']?.toString() ?? '', locale: Localizations.localeOf(context).toString())} · ${_refundStatus(refund['refund_status']?.toString() ?? '', s.isZh)}',
                              ),
                            );
                          }),
                        ],
                        if (canRequestRefund)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () => _requestRefund(order, refundablePayment!, refundableBalance),
                              child: Text(s.isZh ? '申请退款' : 'Request refund'),
                            ),
                          ),

                        if (estimateOnly)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              s.isZh
                                  ? '金额为估算，尚未包含税费及最终运费；暂不支持付款。'
                                  : 'Estimate only. Tax and final shipping are not included; payment is not enabled.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        if (canCancel)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: _cancelling.contains(orderId)
                                  ? null
                                  : () => _cancel(order),
                              child: _cancelling.contains(orderId)
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : Text(s.isZh ? '取消订单并释放库存' : 'Cancel and release stock'),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
