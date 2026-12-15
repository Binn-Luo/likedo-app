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
    setState(() => _future = nextUserId == null ? Future.value([]) : _repository.fetchMyOrders());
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
    const zhMap = {'pending_payment':'待付款','paid':'已付款','processing':'处理中','shipped':'已发货','delivered':'已送达','cancelled':'已取消','partially_refunded':'部分退款','refunded':'已退款','disputed':'争议处理中'};
    const enMap = {'pending_payment':'Awaiting payment','paid':'Paid','processing':'Processing','shipped':'Shipped','delivered':'Delivered','cancelled':'Cancelled','partially_refunded':'Partially refunded','refunded':'Refunded','disputed':'Disputed'};
    return (zh ? zhMap : enMap)[status] ?? status;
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
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return Center(child: Text(s.isZh ? '订单暂时无法加载' : 'Orders could not be loaded'));
          final orders = snapshot.data ?? [];
          if (orders.isEmpty) return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(children: [
              const SizedBox(height: 150),
              Icon(Icons.receipt_long_outlined, size: 52, color: Theme.of(context).colorScheme.outline),
              const SizedBox(height: 12),
              Center(child: Text(s.isZh ? '还没有订单' : 'No orders yet')),
              Center(child: Text(s.isZh ? '完成购买后，订单会显示在这里。' : 'Your purchases will appear here.')),
            ]),
          );
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.separated(
              padding: const EdgeInsets.all(12), itemCount: orders.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final order = orders[index];
                final items = order['order_items'] as List<dynamic>? ?? [];
                return Card(child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(order['order_number'] as String? ?? '', style: const TextStyle(fontWeight: FontWeight.w600))),
                      Chip(label: Text(_status(order['order_status'] as String? ?? '', s.isZh))),
                    ]),
                    const SizedBox(height: 8),
                    ...items.take(3).map((raw) {
                      final item = raw as Map<String, dynamic>;
                      final title = item['product_title_snapshot'] as String? ?? '';
                      final variant = item['variant_title_snapshot'] as String?;
                      final quantity = item['quantity'].toString();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Text(title + (variant == null ? '' : ' · ' + variant) + ' × ' + quantity, maxLines: 2, overflow: TextOverflow.ellipsis),
                      );
                    }),
                    if (items.length > 3) Text(s.isZh ? '另有 ' + (items.length - 3).toString() + ' 件商品' : 'And ' + (items.length - 3).toString() + ' more items'),
                    const Divider(height: 20),
                    Row(children: [
                      Text(s.isZh ? '订单金额' : 'Total'), const Spacer(),
                      Text((order['currency'] as String? ?? '') + ' ' + ((order['grand_total'] as num?) ?? 0).toStringAsFixed(2), style: const TextStyle(fontWeight: FontWeight.bold)),
                    ]),
                  ]),
                ));
              },
            ),
          );
        },
      ),
    );
  }
}
