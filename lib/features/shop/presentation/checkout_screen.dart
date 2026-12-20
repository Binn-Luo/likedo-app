import 'package:airwallex_payment_flutter/airwallex.dart';
import 'package:airwallex_payment_flutter/types/payment_session.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/config/app_config.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/address_repository.dart';
import '../data/order_repository.dart';
import '../../../shared/utils/currency_format.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _addresses = AddressRepository();
  final _orders = OrderRepository();
  String _idempotencyKey = const Uuid().v4();
  List<CustomerAddress> _items = [];
  String? _selectedAddressId;
  List<Map<String, dynamic>>? _createdOrders;
  bool _loading = true;
  bool _submitting = false;
  String? _payingOrderId;
  String? _paymentNotice;
  String? _error;
  int _requestGeneration = 0;
  String? _activeUserId;

  @override
  void initState() {
    super.initState();
    _activeUserId = AuthService.instance.currentUser?.id;
    AuthService.instance.addListener(_handleAuthChanged);
    _loadAddresses();
  }

  void _handleAuthChanged() {
    final nextUserId = AuthService.instance.currentUser?.id;
    if (nextUserId == _activeUserId) return;
    _activeUserId = nextUserId;
    _requestGeneration++;
    _idempotencyKey = const Uuid().v4();
    if (!mounted) return;
    setState(() {
      _items = [];
      _selectedAddressId = null;
      _createdOrders = null;
      _submitting = false;
      _payingOrderId = null;
      _paymentNotice = null;
      _loading = nextUserId != null;
      _error = null;
    });
    if (nextUserId != null) _loadAddresses();
  }

  Future<void> _loadAddresses() async {
    final userId = AuthService.instance.currentUser?.id;
    final generation = ++_requestGeneration;
    if (userId == null) {
      if (mounted) setState(() { _items = []; _loading = false; });
      return;
    }
    if (mounted) setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _addresses.fetchAddresses();
      if (!mounted || generation != _requestGeneration ||
          AuthService.instance.currentUser?.id != userId) return;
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
      if (mounted && generation == _requestGeneration &&
          AuthService.instance.currentUser?.id == userId) setState(() {
        _loading = false;
        _error = AppStrings.of(context).isZh ? '收货地址加载失败' : 'Could not load delivery addresses';
      });
    }
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_handleAuthChanged);
    _requestGeneration++;
    super.dispose();
  }

  Future<void> _addAddress() async {
    await context.push('/addresses');
    if (mounted) await _loadAddresses();
  }

  Future<void> _placeOrder() async {
    final s = AppStrings.of(context);
    final addressId = _selectedAddressId;
    final userId = AuthService.instance.currentUser?.id;
    if (addressId == null || userId == null) return;
    final generation = ++_requestGeneration;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final result = await _orders.createCheckoutOrders(
        addressId: addressId,
        idempotencyKey: _idempotencyKey,
      );
      if (!mounted || generation != _requestGeneration ||
          AuthService.instance.currentUser?.id != userId) return;
      final pricedOrders = <Map<String, dynamic>>[];
      for (final rawOrder in result) {
        final order = Map<String, dynamic>.from(rawOrder);
        final orderId = order['id']?.toString() ?? '';
        if (orderId.isNotEmpty) {
          try {
            final quote = await _orders.finalizeOrderPricing(orderId: orderId);
            if (!mounted || generation != _requestGeneration ||
                AuthService.instance.currentUser?.id != userId) return;
            order.addAll({
              'pricing_status': 'finalized',
              'subtotal': quote['subtotal'],
              'tax_total': quote['tax_total'],
              'shipping_total': quote['shipping_total'],
              'discount_total': quote['discount_total'],
              'grand_total': quote['grand_total'],
            });
          } catch (error) {
            order['pricing_error'] = _pricingMessage(error.toString(), s.isZh);
          }
        }
        pricedOrders.add(order);
      }
      if (!mounted || generation != _requestGeneration ||
          AuthService.instance.currentUser?.id != userId) return;
      setState(() {
        _createdOrders = pricedOrders;
        _submitting = false;
      });
    } catch (error) {
      if (!mounted || generation != _requestGeneration ||
          AuthService.instance.currentUser?.id != userId) return;
      final raw = error.toString();
      final message = raw.contains('INSUFFICIENT_STOCK') || raw.contains('INSUFFICIENT_VARIANT_STOCK')
          ? (s.isZh ? '部分商品库存不足，请返回购物车调整数量。' : 'Some items are out of stock. Please update your cart.')
          : raw.contains('CART_EMPTY')
              ? (s.isZh ? '购物车为空。' : 'Your cart is empty.')
              : raw.contains('PRODUCT_CURRENCY_CHANGED')
                  ? (s.isZh ? '商品币种刚刚发生变化，请重新结算。' : 'A product currency changed. Please retry checkout.')
                  : raw.contains('VARIANT_REQUIRED')
                  ? (s.isZh ? '该商品必须选择具体规格，请返回购物车选择 SKU。' : 'This product requires a specific SKU. Return to the cart and choose a variant.')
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

  Future<void> _payForOrder(Map<String, dynamic> order, bool zh) async {
    if (!AppConfig.airwallexCheckoutEnabled || _payingOrderId != null) return;
    final orderId = order['id']?.toString() ?? '';
    CustomerAddress? address;
    for (final item in _items) {
      if (item.id == _selectedAddressId) {
        address = item;
        break;
      }
    }
    if (orderId.isEmpty || address == null) {
      setState(() {
        _paymentNotice = zh
            ? '收货地址不可用，请重新选择后再试。'
            : 'The delivery address is unavailable. Please select it again.';
      });
      return;
    }

    final countryCode = address.countryCode.trim().toUpperCase();
    if (!RegExp(r'^[A-Z]{2}
    if (raw.contains('CURRENCY_METADATA_NOT_CONFIGURED')) {
      return zh ? '该币种的精度配置尚未完成，暂时无法确认最终金额。' : 'Currency precision is not configured yet; the final total is unavailable.';
    }
    if (raw.contains('SHIPPING_RATE_NOT_CONFIGURED')) {
      return zh ? '商家尚未配置该收货地区的运费规则，订单暂时只能显示估算金额。' : 'The seller has not configured shipping for this destination; the order remains an estimate.';
    }
    if (raw.contains('TAX_RULE_NOT_CONFIGURED')) {
      return zh ? '该地区或商品类别的税费规则尚未配置，订单暂时只能显示估算金额。' : 'Tax rules for this destination or product category are not configured; the order remains an estimate.';
    }
    if (raw.contains('ORDER_RESERVATION_EXPIRED')) {
      return zh ? '库存预留已过期，请重新创建订单。' : 'The inventory reservation expired. Please create the order again.';
    }
    return zh ? '最终报价暂不可用，订单仍为估算金额。' : 'The final quote is unavailable; this order remains an estimate.';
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
                                ? '系统会按币种创建订单并预留库存 20 分钟，随后尝试按收货地区税费和商家运费规则生成正式报价。若规则未配置，订单会保留估算金额且不能付款。支付渠道尚未配置，不会扣款。'
                                : 'Orders are grouped by currency and inventory is reserved for 20 minutes. The app then calculates a final quote from destination tax and seller shipping rules. If rules are missing, the order remains estimate-only and cannot be paid. No payment provider is configured, so no charge will be made.'),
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
                ? '库存已临时预留 20 分钟。正式报价可用时会显示确认金额；目前支付渠道尚未配置，不会产生扣款。'
                : 'Inventory is reserved for 20 minutes. A confirmed quote is shown when pricing rules are available. Payment is not enabled yet and no charge has been made.',
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 20),
        ...orders.map((order) {
          final finalized = order['pricing_status'] == 'finalized';
          final pricingError = order['pricing_error']?.toString();
          final currency = order['currency']?.toString() ?? '';
          final totalValue = order['grand_total'] as num?;
          final total = totalValue == null
              ? '--'
              : formatCurrencyAmount(totalValue, currency, locale: Localizations.localeOf(context).toString());
          final orderId = order['id']?.toString() ?? '';
          return Card(
            child: ListTile(
              title: Text(order['order_number']?.toString() ?? ''),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(total),
                  Text(finalized
                      ? (zh ? '正式报价已确认' : 'Final quote confirmed')
                      : (pricingError ?? (zh ? '当前为估算金额' : 'Estimate only'))),
                  if (finalized && !AppConfig.airwallexCheckoutEnabled)
                    Text(zh ? '支付通道配置中，暂未开放扣款。' : 'Payment setup is pending; checkout is not enabled yet.'),
                ],
              ),
              trailing: finalized
                  ? (_payingOrderId == orderId
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : FilledButton(
                          onPressed: AppConfig.airwallexCheckoutEnabled
                              ? () => _payForOrder(order, zh)
                              : null,
                          child: Text(zh ? '立即支付' : 'Pay'),
                        ))
                  : null,
            ),
          );
        }),
        if (_paymentNotice != null) ...[
          const SizedBox(height: 12),
          Text(
            _paymentNotice!,
            style: TextStyle(color: Theme.of(context).colorScheme.primary),
          ),
        ],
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
).hasMatch(countryCode)) {
      setState(() {
        _paymentNotice = zh
            ? '收货国家/地区代码无效，暂时无法发起支付。'
            : 'The delivery country code is invalid; payment cannot start.';
      });
      return;
    }

    setState(() {
      _payingOrderId = orderId;
      _paymentNotice = null;
      _error = null;
    });

    try {
      final payment = await _orders.createAirwallexPaymentIntent(
        orderId: orderId,
        idempotencyKey: '$_idempotencyKey:$orderId',
      );
      if (!mounted) return;

      final session = OneOffSession(
        paymentIntentId: payment['payment_intent_id'] as String,
        clientSecret: payment['client_secret'] as String,
        amount: (payment['amount'] as num).toDouble(),
        currency: (payment['currency'] as String).toUpperCase(),
        countryCode: countryCode,
        returnUrl: 'airwallexcheckout://com.example.likedo',
        autoCapture: true,
        isBillingRequired: true,
        isEmailRequired: false,
      );

      final result = await Airwallex().presentEntirePaymentFlow(session);
      if (!mounted) return;
      setState(() {
        _paymentNotice = switch (result.status) {
          'success' => zh
              ? '支付已提交，正在等待 LikeDo 服务器验证。订单状态以服务器确认为准。'
              : 'Payment submitted. LikeDo is waiting for server verification; the server remains authoritative for order status.',
          'inProgress' => zh
              ? '支付正在处理中，请稍后到订单页面查看状态。'
              : 'Payment is processing. Check the order page again shortly.',
          'cancelled' => zh ? '支付已取消。' : 'Payment was cancelled.',
          _ => zh
              ? '支付结果暂不可确认，请稍后查看订单状态。'
              : 'The payment result is not yet confirmed. Check the order status later.',
        };
      });
    } catch (error) {
      if (!mounted) return;
      final raw = error.toString();
      final message = raw.contains('AIRWALLEX_CREDENTIALS_NOT_CONFIGURED') ||
              raw.contains('FUNCTION_NOT_FOUND') ||
              raw.contains('404')
          ? (zh
              ? '支付服务尚未完成服务器配置，当前不会扣款。'
              : 'The payment service is not configured on the server yet. No charge was made.')
          : (zh
              ? '暂时无法发起支付，请稍后重试。'
              : 'Could not start payment. Please try again later.');
      setState(() => _paymentNotice = message);
    } finally {
      if (mounted) setState(() => _payingOrderId = null);
    }
  }

  String _pricingMessage(String raw, bool zh) {
    if (raw.contains('CURRENCY_METADATA_NOT_CONFIGURED')) {
      return zh ? '该币种的精度配置尚未完成，暂时无法确认最终金额。' : 'Currency precision is not configured yet; the final total is unavailable.';
    }
    if (raw.contains('SHIPPING_RATE_NOT_CONFIGURED')) {
      return zh ? '商家尚未配置该收货地区的运费规则，订单暂时只能显示估算金额。' : 'The seller has not configured shipping for this destination; the order remains an estimate.';
    }
    if (raw.contains('TAX_RULE_NOT_CONFIGURED')) {
      return zh ? '该地区或商品类别的税费规则尚未配置，订单暂时只能显示估算金额。' : 'Tax rules for this destination or product category are not configured; the order remains an estimate.';
    }
    if (raw.contains('ORDER_RESERVATION_EXPIRED')) {
      return zh ? '库存预留已过期，请重新创建订单。' : 'The inventory reservation expired. Please create the order again.';
    }
    return zh ? '最终报价暂不可用，订单仍为估算金额。' : 'The final quote is unavailable; this order remains an estimate.';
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
                                ? '系统会按币种创建订单并预留库存 20 分钟，随后尝试按收货地区税费和商家运费规则生成正式报价。若规则未配置，订单会保留估算金额且不能付款。支付渠道尚未配置，不会扣款。'
                                : 'Orders are grouped by currency and inventory is reserved for 20 minutes. The app then calculates a final quote from destination tax and seller shipping rules. If rules are missing, the order remains estimate-only and cannot be paid. No payment provider is configured, so no charge will be made.'),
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
                ? '库存已临时预留 20 分钟。正式报价可用时会显示确认金额；目前支付渠道尚未配置，不会产生扣款。'
                : 'Inventory is reserved for 20 minutes. A confirmed quote is shown when pricing rules are available. Payment is not enabled yet and no charge has been made.',
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 20),
        ...orders.map((order) {
          final finalized = order['pricing_status'] == 'finalized';
          final pricingError = order['pricing_error']?.toString();
          final currency = order['currency']?.toString() ?? '';
          final totalValue = order['grand_total'] as num?;
          final total = totalValue == null
              ? '--'
              : formatCurrencyAmount(totalValue, currency, locale: Localizations.localeOf(context).toString());
          return Card(
            child: ListTile(
              title: Text(order['order_number']?.toString() ?? ''),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$total · ${zh ? '暂不可付款' : 'Payment unavailable'}'),
                  Text(finalized
                      ? (zh ? '正式报价已确认' : 'Final quote confirmed')
                      : (pricingError ?? (zh ? '当前为估算金额' : 'Estimate only'))),
                ],
              ),
            ),
          );
        }),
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
