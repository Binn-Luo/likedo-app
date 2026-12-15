import 'package:flutter/material.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/order_repository.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});
  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  final _repository = OrderRepository();
  late Future<List<Map<String, dynamic>>> _future;
  final Set<String> _cancelling = {};
  String? _userId;

  @override
  void initState() {
    super.initState();
    _userId = AuthService.instance.currentUser?.id;
    AuthService.instance.addListener(_onAuthChanged);
    _future = _repository.fetchMyOrders();
  }

  void _onAuthChanged() {
    final nextUserId = AuthService.instance.currentUser?.id;
    if (nextUserId == _userId) return;
    _userId = nextUserId;
    if (!mounted) return;
    setState(() {
      _cancelling.clear();
      _future = nextUserId == null ? Future.value([]) : _repository.fetchMyOrders();
    });
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_onAuthChanged);
    super.dispose();
  }

  Future<void> _refresh() async {
    final next = _repository.fetchMyOrders();
    setState(() => _future = next);
    await next;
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

  Future<void> _cancel(Map<String, dynamic> order) async {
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
    if (confirmed != true || !mounted) return;
    setState(() => _cancelling.add(id));
    try {
      final cancelled = await _repository.cancelOrder(id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(cancelled
              ? (zh ? '订单已取消，库存已释放' : 'Order cancelled and stock released')
              : (zh ? '订单状态已变化，无法取消' : 'Order status changed; it can no longer be cancelled')),
        ),
      );
      await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(zh ? '取消失败，请稍后重试' : 'Could not cancel order')),
        );
      }
    } finally {
      if (mounted) setState(() => _cancelling.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (!AuthService.instance.isSignedIn) {
      return Scaffold(
        appBar: AppBar(title: Text(s.isZh ? '我的订单' : 'My orders')),
        body: Center(child: FilledButton(
          onPressed: () => requireSignIn(context, reason: 'orders'),
          child: Text(s.login),
        )),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(s.isZh ? '我的订单' : 'My orders')),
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
                        ...items.take(3).map((raw) {
                          final item = raw as Map<String, dynamic>;
                          final title = item['product_title_snapshot'] as String? ?? '';
                          final variant = item['variant_title_snapshot'] as String?;
                          final sku = item['sku_snapshot'] as String?;
                          final quantity = item['quantity'].toString();
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Text(
                              title
                                  + (variant == null ? '' : ' · ' + variant)
                                  + (sku == null || sku.isEmpty ? '' : ' · SKU ' + sku)
                                  + ' × ' + quantity,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }),
                        if (items.length > 3)
                          Text(s.isZh
                              ? '另有 ' + (items.length - 3).toString() + ' 件商品'
                              : 'And ' + (items.length - 3).toString() + ' more items'),
                        const Divider(height: 20),
                        Row(children: [
                          Text(s.isZh ? '商品金额' : 'Items subtotal'),
                          const Spacer(),
                          Text(
                            (order['currency'] as String? ?? '')
                                + ' '
                                + ((order['grand_total'] as num?) ?? 0).toStringAsFixed(2),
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
                                shipmentStatus,
                              ].where((value) => value.isNotEmpty).join(' · ')),
                            );
                          }),
                        ],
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
