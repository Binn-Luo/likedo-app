import 'package:flutter/material.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/seller_order_repository.dart';

class SellerOrdersScreen extends StatefulWidget {
  const SellerOrdersScreen({super.key});

  @override
  State<SellerOrdersScreen> createState() => _SellerOrdersScreenState();
}

class _SellerOrdersScreenState extends State<SellerOrdersScreen> {
  final _repository = SellerOrderRepository();
  late Future<List<Map<String, dynamic>>> _future;
  final Set<String> _busy = {};
  String? _userId;

  @override
  void initState() {
    super.initState();
    _userId = AuthService.instance.currentUser?.id;
    AuthService.instance.addListener(_onAuthChanged);
    _future = _repository.fetchMine();
  }

  void _onAuthChanged() {
    final nextUserId = AuthService.instance.currentUser?.id;
    if (nextUserId == _userId) return;
    _userId = nextUserId;
    if (!mounted) return;
    setState(() {
      _busy.clear();
      _future = nextUserId == null ? Future.value([]) : _repository.fetchMine();
    });
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_onAuthChanged);
    super.dispose();
  }

  Future<void> _reload() async {
    final next = _repository.fetchMine();
    setState(() => _future = next);
    await next;
  }

  Future<void> _markProcessing(String id) async {
    final zh = AppStrings.of(context).isZh;
    setState(() => _busy.add(id));
    try {
      await _repository.markProcessing(id);
      await _reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(zh ? '更新订单失败' : 'Could not update order')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  Future<void> _markShipped(String id) async {
    final zh = AppStrings.of(context).isZh;
    final carrier = TextEditingController();
    final tracking = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(zh ? '填写物流信息' : 'Add shipping details'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: carrier,
                decoration: InputDecoration(
                  labelText: zh ? '物流公司' : 'Carrier',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: tracking,
                decoration: InputDecoration(
                  labelText: zh ? '物流单号' : 'Tracking number',
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(zh ? '取消' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              ctx,
              carrier.text.trim().isNotEmpty && tracking.text.trim().isNotEmpty,
            ),
            child: Text(zh ? '确认发货' : 'Confirm shipment'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      carrier.dispose();
      tracking.dispose();
      return;
    }
    setState(() => _busy.add(id));
    try {
      await _repository.markShipped(
        orderId: id,
        carrier: carrier.text.trim(),
        trackingNumber: tracking.text.trim(),
      );
      await _reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(zh ? '发货失败，请确认订单已付款' : 'Could not ship. Confirm the order is paid.')),
        );
      }
    } finally {
      carrier.dispose();
      tracking.dispose();
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  String _addressText(dynamic raw) {
    if (raw is! Map) return '';
    final parts = [
      raw['state_region'],
      raw['city'],
      raw['district'],
      raw['address_line1'],
      raw['address_line2'],
      raw['postal_code'],
      raw['country_code'],
    ];
    return parts
        .where((value) => value is String && value.trim().isNotEmpty)
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final zh = s.isZh;
    if (!AuthService.instance.isSignedIn) {
      return Scaffold(
        appBar: AppBar(title: Text(zh ? '卖家订单' : 'Seller orders')),
        body: Center(
          child: FilledButton(
            onPressed: () => requireSignIn(context, reason: 'seller_orders'),
            child: Text(s.login),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(zh ? '卖家订单' : 'Seller orders')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text(zh ? '订单加载失败' : 'Could not load seller orders'));
          }
          final orders = snapshot.data ?? [];
          if (orders.isEmpty) {
            return RefreshIndicator(
              onRefresh: _reload,
              child: ListView(children: [
                const SizedBox(height: 150),
                const Icon(Icons.inventory_2_outlined, size: 52),
                const SizedBox(height: 12),
                Center(child: Text(zh ? '暂时没有买家订单' : 'No buyer orders yet')),
              ]),
            );
          }
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: orders.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final order = orders[index];
                final id = order['id'] as String;
                final status = order['order_status']?.toString() ?? '';
                final items = order['items'] as List<dynamic>? ?? [];
                final shipment = order['shipment'] as Map<String, dynamic>?;
                final address = order['shipping_address_snapshot'];
                final canFulfill = status == 'paid' || status == 'processing';
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(
                            child: Text(
                              order['order_number']?.toString() ?? '',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          Chip(label: Text(status)),
                        ]),
                        const SizedBox(height: 8),
                        ...items.map((raw) {
                          final item = raw as Map<String, dynamic>;
                          final variant = item['variant_title_snapshot']?.toString();
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Text(
                              (item['product_title_snapshot']?.toString() ?? '')
                                  + (variant == null ? '' : ' · ' + variant)
                                  + ' × ' + (item['quantity']?.toString() ?? '1'),
                            ),
                          );
                        }),
                        const Divider(height: 20),
                        Text(zh ? '收件人' : 'Recipient',
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        if (address is Map) ...[
                          Text('${address['recipient_name'] ?? ''} · ${address['phone'] ?? ''}'),
                          Text(_addressText(address)),
                          if ((address['delivery_notes']?.toString() ?? '').isNotEmpty)
                            Text((zh ? '备注：' : 'Notes: ') + address['delivery_notes'].toString()),
                        ],
                        if (shipment != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            '${shipment['carrier'] ?? ''} · ${shipment['tracking_number'] ?? ''} · ${shipment['shipment_status'] ?? ''}',
                          ),
                        ],
                        const SizedBox(height: 8),
                        if (status == 'pending_payment')
                          Text(
                            zh ? '买家尚未付款，暂不能处理或发货。' : 'Awaiting buyer payment. Fulfillment is locked.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        if (canFulfill)
                          Wrap(
                            spacing: 8,
                            children: [
                              if (status == 'paid')
                                OutlinedButton(
                                  onPressed: _busy.contains(id) ? null : () => _markProcessing(id),
                                  child: Text(zh ? '开始备货' : 'Start preparing'),
                                ),
                              FilledButton(
                                onPressed: _busy.contains(id) ? null : () => _markShipped(id),
                                child: Text(zh ? '填写物流并发货' : 'Add tracking & ship'),
                              ),
                            ],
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
