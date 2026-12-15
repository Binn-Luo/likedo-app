import 'package:flutter/material.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/shop_repository.dart';
import 'addresses_screen.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});
  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final _repository = ShopRepository();
  List<ShopCartItem> _items = [];
  bool _loading = true;
  String? _userId;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _userId = AuthService.instance.currentUser?.id;
    AuthService.instance.addListener(_onAuthChanged);
    _load();
  }

  void _onAuthChanged() {
    final nextUserId = AuthService.instance.currentUser?.id;
    if (nextUserId == _userId) return;
    _userId = nextUserId;
    if (!mounted) return;
    setState(() => _items = []);
    _load();
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_onAuthChanged);
    _loadGeneration++;
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    if (!AuthService.instance.isSignedIn) {
      if (mounted) setState(() { _items = []; _loading = false; });
      return;
    }
    setState(() => _loading = true);
    try {
      final items = await _repository.fetchCart();
      if (!mounted || generation != _loadGeneration || AuthService.instance.currentUser?.id != _userId) return;
      setState(() { _items = items; _loading = false; });
    } catch (_) {
      if (mounted && generation == _loadGeneration) setState(() { _items = []; _loading = false; });
    }
  }

  Future<void> _change(ShopCartItem item, int quantity) async {
    await _repository.setQuantity(item.id, quantity);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final totals = <String, num>{};
    for (final item in _items) {
      totals.update(item.product.currency, (value) => value + item.product.price * item.quantity,
          ifAbsent: () => item.product.price * item.quantity);
    }
    return Scaffold(
      appBar: AppBar(title: Text(s.isZh ? '购物车' : 'Shopping cart'), actions: [
        TextButton.icon(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddressesScreen())), icon: const Icon(Icons.location_on_outlined), label: Text(s.isZh ? '地址' : 'Addresses')),
      ]),
      body: !_loading && !AuthService.instance.isSignedIn
        ? Center(child: FilledButton(onPressed: () => requireSignIn(context, reason: 'view_cart'), child: Text(s.login)))
        : _loading ? const Center(child: CircularProgressIndicator())
        : _items.isEmpty ? Center(child: Text(s.isZh ? '购物车还是空的' : 'Your cart is empty'))
        : ListView.separated(
            padding: const EdgeInsets.all(12), itemCount: _items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final item = _items[index];
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(vertical: 6),
                leading: SizedBox(width: 60, height: 60, child: item.product.coverImageUrl == null
                  ? const Icon(Icons.shopping_bag_outlined, size: 32)
                  : Image.network(item.product.coverImageUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined))),
                title: Text(item.product.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text('${item.product.currency} ${item.product.price.toStringAsFixed(2)}'),
                trailing: SizedBox(width: 116, child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  IconButton(visualDensity: VisualDensity.compact, onPressed: () => _change(item, item.quantity - 1), icon: const Icon(Icons.remove_circle_outline)),
                  Text('${item.quantity}'),
                  IconButton(visualDensity: VisualDensity.compact, onPressed: item.quantity < item.product.stockQuantity ? () => _change(item, item.quantity + 1) : null, icon: const Icon(Icons.add_circle_outline)),
                ])),
              );
            },
          ),
      bottomNavigationBar: _items.isEmpty || _loading ? null : SafeArea(child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ...totals.entries.map((entry) => Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(children: [
              Text(s.isZh ? '商品小计 · ${entry.key}' : 'Subtotal · ${entry.key}'), const Spacer(),
              Text(entry.value.toStringAsFixed(2), style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          )),
          const SizedBox(height: 10),
          SizedBox(width: double.infinity, child: FilledButton(
            onPressed: () => showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(
              title: Text(s.isZh ? '结算准备中' : 'Checkout setup'),
              content: Text(s.isZh
                ? '购物车已接通。正式收款前还需配置支付服务商、税费、配送和订单风控。当前不会模拟扣款。'
                : 'Your cart is connected. A payment provider, tax, shipping and order risk checks must be configured before accepting real payments. No charge will be simulated.'),
              actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(s.isZh ? '知道了' : 'OK'))],
            )),
            child: Text(s.isZh ? '继续结算' : 'Continue to checkout'),
          )),
        ]),
      )),
    );
  }
}
