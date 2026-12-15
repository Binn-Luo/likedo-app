import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/address_repository.dart';
import '../data/order_repository.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _addresses = AddressRepository();
  final _orders = OrderRepository();
  final _idempotencyKey = const Uuid().v4();
  List<CustomerAddress> _items = [];
  String? _selectedAddressId;
  List<Map<String, dynamic>>? _createdOrders;
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  String? _userId;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _userId = AuthService.instance.currentUser?.id;
    AuthService.instance.addListener(_onAuthChanged);
    _loadAddresses();
  }

  void _onAuthChanged() {
    final nextUserId = AuthService.instance.currentUser?.id;
    if (nextUserId == _userId) return;
    _userId = nextUserId;
    if (!mounted) return;
    setState(() {
      _items = [];
      _selectedAddressId = null;
      _createdOrders = null;
      _submitting = false;
      _error = null;
      _loading = nextUserId != null;
    });
    _loadAddresses();
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_onAuthChanged);
    _loadGeneration++;
    super.dispose();
  }

  Future<void> _loadAddresses() async {
    final generation = ++_loadGeneration;
    if (!AuthService.instance.isSignedIn) {
      if (mounted) setState(() { _items = []; _selectedAddressId = null; _loading = false; });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _addresses.fetchAddresses();
      if (!mounted || generation != _loadGeneration || AuthService.instance.currentUser?.id != _userId) return;
      setState(() {
        _items = rows;
        if (_selectedAddressId == null && rows.isNotEmpty) {
          _selectedAddressId = rows.firstWhere(
            (a) => a.isDefault,
            orElse: () => rows.first,
          ).id;
        }
        _loading = false;
      });
    } catch (_) {
      if (mounted && generation == _loadGeneration) setState(() {
        _loading = false;
        _error = AppStrings.of(context).isZh ? '收货地址加载失败' : 'Could not load delivery addresses';
      });
    }
  }

  Future<void> _addAddress() async {
    await context.push('/addresses');
    if (mounted) await _loadAddresses();
  }

  Future<void> _placeOrder() async {
    final s = AppStrings.of(context);
    final addressId = _selectedAddressId;
    final requestUserId = AuthService.instance.currentUser?.id;
    if (addressId == null || requestUserId == null) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final result = await _orders.createCheckoutOrders(
        addressId: addressId,
        idempotencyKey: _idempotencyKey,
      );
      if (!mounted || AuthService.instance.currentUser?.id != requestUserId) return;
      setState(() {
        _createdOrders = result;
        _submitting = false;
      });
    } catch (error) {
      if (!mounted || AuthService.instance.currentUser?.id != requestUserId) return;
      final raw = error.toString();
      final message = raw.contains('INSUFFICIENT_STOCK') || raw.contains('INSUFFICIENT_VARIANT_STOCK')
          ? (s.isZh ? '部分商品库存不足，请返回购物车调整数量。' : 'Some items are out of stock. Please update your cart.')
          : raw.contains('CART_EMPTY')
              ? (s.isZh ? '购物车为空。' : 'Your cart is empty.')
              : raw.contains('PRODUCT_CURRENCY_CHANGED')
                  ? (s.isZh ? '商品币种刚刚发生变化，请重新结算。' : 'A product currency changed. Please retry checkout.')
                  : raw.contains('VARIANT_UNAVAILABLE') || raw.contains('PRODUCT_UNAVAILABLE')
                  ? (s.isZh ? '商品或规格已下架，请返回购物车检查。' : 'A product or SKU is no longer available.')
                  : raw.contains('ADDRESS_NOT_FOUND')
                  ? (s.isZh ? '收货地址已失效，请重新选择。' : 'The selected address is no longer available.')
                  : (s.isZh ? '暂时无法创建订单，请稍后重试。' : 'Could not create the order. Please try again.');
      setState(() {
        _error = message;
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final zh = s.isZh;
    if (!AuthService.instance.isSignedIn) {
      return Scaffold(
        appBar: AppBar(title: Text(zh ? '确认订单' : 'Checkout')),
        body: Center(
          child: FilledButton(
            onPressed: () => requireSignIn(context, reason: 'checkout'),
            child: Text(s.login),
          ),
        ),
      );
    }

    final created = _createdOrders;
    return Scaffold(
      appBar: AppBar(title: Text(zh ? '确认订单' : 'Checkout')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : created != null
              ? _successContent(created, zh)
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(zh ? '收货地址' : 'Delivery address',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 10),
                    if (_items.isEmpty)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.location_off_outlined),
                          title: Text(zh ? '还没有收货地址' : 'No delivery address yet'),
                          trailing: TextButton(
                            onPressed: _addAddress,
                            child: Text(zh ? '添加' : 'Add'),
                          ),
                        ),
                      )
                    else
                      ..._items.map((address) {
                        final line = [
                          address.stateRegion,
                          address.city,
                          address.district,
                          address.addressLine1,
                          address.addressLine2,
                          address.postalCode,
                          address.countryCode,
                        ].where((value) => value != null && value.trim().isNotEmpty).join(' ');
                        return Card(
                          child: RadioListTile<String>(
                            value: address.id,
                            groupValue: _selectedAddressId,
                            onChanged: (value) => setState(() => _selectedAddressId = value),
                            title: Text('${address.recipientName} · ${address.phone}'),
                            subtitle: Text(line),
                            secondary: address.isDefault
                                ? Chip(label: Text(zh ? '默认' : 'Default'))
                                : null,
                          ),
                        );
                      }),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _addAddress,
                        icon: const Icon(Icons.add),
                        label: Text(zh ? '管理收货地址' : 'Manage addresses'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(zh ? '订单说明' : 'Order notes',
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 8),
                            Text(zh
                                ? '系统会按币种分别创建订单，并预留库存 20 分钟。当前显示的是商品金额估算，尚未计入当地税费、最终运费和折扣。支付服务商尚未配置，因此不会扣款。'
                                : 'Orders are grouped by currency and inventory is reserved for 20 minutes. This is an item-price estimate only; local tax, final shipping and discounts are not included. No payment provider is configured, so no charge will be made.'),
                          ],
                        ),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    ],
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: _selectedAddressId == null || _submitting ? null : _placeOrder,
                      child: _submitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(zh ? '创建订单并预留库存' : 'Create order and reserve stock'),
                    ),
                  ],
                ),
    );
  }

  Widget _successContent(List<Map<String, dynamic>> orders, bool zh) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 24),
        Icon(Icons.check_circle_outline,
            size: 64, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 16),
        Center(
          child: Text(
            zh ? '订单已创建' : 'Order created',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            zh
                ? '库存已临时预留 20 分钟。当前尚不能付款，不会产生扣款。'
                : 'Inventory is reserved for 20 minutes. Payment is not enabled yet and no charge has been made.',
          ),
        ),
        const SizedBox(height: 20),
        ...orders.map((order) => Card(
              child: ListTile(
                title: Text(order['order_number']?.toString() ?? ''),
                subtitle: Text('${order['currency']} ${order['grand_total']} · ${zh ? '待付款' : 'Awaiting payment'}'),
              ),
            )),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => context.go('/orders'),
          child: Text(zh ? '查看我的订单' : 'View my orders'),
        ),
        TextButton(
          onPressed: () => context.go('/shop'),
          child: Text(zh ? '返回商城' : 'Back to shop'),
        ),
      ],
    );
  }
}
