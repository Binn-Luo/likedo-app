import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../../../shared/utils/cart_mutation_guard.dart';
import '../data/shop_repository.dart';
import 'addresses_screen.dart';
import '../../../shared/utils/currency_format.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});
  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final _repository = ShopRepository();
  List<ShopCartItem> _items = [];
  bool _loading = true;
  int _loadGeneration = 0;
  String? _activeUserId;
  final _mutationGuard = CartMutationGuard();

  @override
  void initState() {
    super.initState();
    _activeUserId = AuthService.instance.currentUser?.id;
    AuthService.instance.addListener(_handleAuthChanged);
    _load();
  }

  void _handleAuthChanged() {
    final nextUserId = AuthService.instance.currentUser?.id;
    if (nextUserId == _activeUserId) return;
    _activeUserId = nextUserId;
    _loadGeneration++;
    _mutationGuard.invalidate();
    if (!mounted) return;
    setState(() {
      _items = [];
      _loading = nextUserId != null;
    });
    if (nextUserId != null) _load();
  }

  Future<void> _load() async {
    final userId = AuthService.instance.currentUser?.id;
    final generation = ++_loadGeneration;
    if (userId == null) {
      if (mounted) setState(() { _items = []; _loading = false; });
      return;
    }
    if (mounted) setState(() => _loading = true);
    try {
      final items = await _repository.fetchCart();
      if (!mounted || generation != _loadGeneration ||
          AuthService.instance.currentUser?.id != userId) return;
      setState(() { _items = items; _loading = false; });
    } catch (_) {
      if (!mounted || generation != _loadGeneration ||
          AuthService.instance.currentUser?.id != userId) return;
      setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_handleAuthChanged);
    _loadGeneration++;
    super.dispose();
  }

  Future<void> _change(ShopCartItem item, int quantity) async {
    final userId = AuthService.instance.currentUser?.id;
    if (userId == null) return;
    final mutationToken = _mutationGuard.begin(item.id);
    if (mutationToken == null) return;
    if (mounted) setState(() {});
    try {
      await _repository.setQuantity(item.id, quantity);
      if (!mounted || AuthService.instance.currentUser?.id != userId) return;
      await _load();
    } catch (_) {
      if (!mounted || AuthService.instance.currentUser?.id != userId) return;
      final zh = AppStrings.of(context).isZh;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(zh ? '更新购物车失败，请重试' : 'Could not update cart. Try again.'),
      ));
    } finally {
      _mutationGuard.finish(item.id, mutationToken);
      if (mounted) setState(() {});
    }
  }

  Future<void> _remove(ShopCartItem item) async {
    final userId = AuthService.instance.currentUser?.id;
    if (userId == null) return;
    final mutationToken = _mutationGuard.begin(item.id);
    if (mutationToken == null) return;
    if (mounted) setState(() {});
    try {
      await _repository.removeFromCart(item.id);
      if (!mounted || AuthService.instance.currentUser?.id != userId) return;
      await _load();
    } catch (_) {
      if (!mounted || AuthService.instance.currentUser?.id != userId) return;
      final zh = AppStrings.of(context).isZh;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(zh ? '移除商品失败，请重试' : 'Could not remove item. Try again.'),
      ));
    } finally {
      _mutationGuard.finish(item.id, mutationToken);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final totals = <String, num>{};
    for (final item in _items) {
      totals.update(item.product.currency, (value) => value + item.unitPrice * item.quantity,
          ifAbsent: () => item.unitPrice * item.quantity);
    }
    final hasUnavailableItems = _items.any((item) => item.variantUnavailable || item.quantity > item.stockQuantity);
    final hasActiveMutations = _mutationGuard.hasActiveMutations;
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
              final isMutating = _mutationGuard.isActive(item.id);
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(vertical: 6),
                leading: SizedBox(width: 60, height: 60, child: item.product.coverImageUrl == null
                  ? const Icon(Icons.shopping_bag_outlined, size: 32)
                  : Image.network(item.product.coverImageUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined))),
                title: Text(item.product.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text([
                  formatCurrencyAmount(item.unitPrice, item.product.currency, locale: Localizations.localeOf(context).toString()),
                  if (item.variantTitle != null) item.variantTitle!,
                  if (item.variantSku != null && item.variantSku!.isNotEmpty) 'SKU ${item.variantSku}',
                  if (item.variantUnavailable) s.isZh ? '商品或规格已下架，请移除' : 'Product or SKU unavailable, remove it',
                ].join(' · ')),
                trailing: SizedBox(width: 150, child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  IconButton(visualDensity: VisualDensity.compact, onPressed: isMutating ? null : () => _change(item, item.quantity - 1), icon: const Icon(Icons.remove_circle_outline)),
                  Text('${item.quantity}'),
                  IconButton(visualDensity: VisualDensity.compact, onPressed: !isMutating && item.quantity < item.stockQuantity ? () => _change(item, item.quantity + 1) : null, icon: const Icon(Icons.add_circle_outline)),
                  IconButton(visualDensity: VisualDensity.compact, tooltip: s.isZh ? '移除' : 'Remove', onPressed: isMutating ? null : () => _remove(item), icon: const Icon(Icons.delete_outline)),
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
              Text(formatCurrencyAmount(entry.value, entry.key, locale: Localizations.localeOf(context).toString()), style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          )),
          const SizedBox(height: 10),
          if (hasUnavailableItems)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(s.isZh ? '部分商品或规格缺货，请调整数量或移除后再结算。' : 'Some items are unavailable or exceed stock. Adjust quantities or remove them before checkout.', style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          SizedBox(width: double.infinity, child: FilledButton(
            onPressed: hasUnavailableItems || hasActiveMutations
                ? null
                : () => context.push('/shop/checkout'),
            child: Text(s.isZh ? '继续结算' : 'Continue to checkout'),
          )),
        ]),
      )),
    );
  }
}
