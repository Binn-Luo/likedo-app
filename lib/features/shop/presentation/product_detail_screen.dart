import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/shop_repository.dart';
import '../../../shared/utils/currency_format.dart';

class ProductDetailScreen extends StatefulWidget {
  const ProductDetailScreen({super.key, required this.productId});
  final String productId;

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  final _repository = ShopRepository();
  late Future<ShopProduct?> _future;
  int _imageIndex = 0;
  String? _selectedVariantId;
  bool _addingToCart = false;

  @override
  void initState() {
    super.initState();
    _future = _repository.fetchProduct(widget.productId);
  }

  ShopProductVariant? _selectedVariant(ShopProduct product) {
    if (product.variants.isEmpty) return null;
    for (final variant in product.variants) {
      if (variant.id == _selectedVariantId && variant.isActive) return variant;
    }
    for (final variant in product.variants) {
      if (variant.isActive && variant.stockQuantity > 0) return variant;
    }
    for (final variant in product.variants) {
      if (variant.isActive) return variant;
    }
    return null;
  }

  Future<void> _add(ShopProduct product, ShopProductVariant? variant) async {
    if (_addingToCart) return;
    setState(() => _addingToCart = true);
    final s = AppStrings.of(context);
    String? userId;
    try {
      final allowed = await requireSignIn(context, reason: 'add_to_cart');
      if (!allowed || !mounted) return;
      userId = AuthService.instance.currentUser?.id;
      if (userId == null) return;

      await _repository.addToCart(product.id, variantId: variant?.id);
      if (!mounted || AuthService.instance.currentUser?.id != userId) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(s.isZh ? '已加入购物车' : 'Added to cart'),
        action: SnackBarAction(
          label: s.isZh ? '查看购物车' : 'View cart',
          onPressed: () => context.push('/shop/cart'),
        ),
      ));
    } catch (error) {
      if (!mounted || AuthService.instance.currentUser?.id != userId) return;
      final raw = error.toString().toLowerCase();
      final message = raw.contains('insufficient_stock') ||
              raw.contains('insufficient_variant_stock') ||
              raw.contains('out of stock')
          ? (s.isZh ? '库存不足，请调整后重试。' : 'Not enough stock. Please try again.')
          : raw.contains('variant_unavailable') ||
                  raw.contains('product_unavailable')
              ? (s.isZh ? '该商品或规格已下架。' : 'This product or variant is unavailable.')
              : (s.isZh ? '添加失败，请重试。' : 'Could not add item. Please try again.');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } finally {
      if (mounted) setState(() => _addingToCart = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final zh = s.isZh;
    return Scaffold(
      appBar: AppBar(title: Text(zh ? '商品详情' : 'Product details')),
      body: FutureBuilder<ShopProduct?>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final product = snapshot.data;
          if (snapshot.hasError || product == null) {
            return Center(child: Text(zh ? '商品不存在或已下架' : 'Product unavailable'));
          }
          final variant = _selectedVariant(product);
          final price = variant?.price ?? product.price;
          final stock = product.variants.isNotEmpty
              ? (variant?.stockQuantity ?? 0)
              : product.stockQuantity;
          final images = <String>{
            if (product.coverImageUrl?.isNotEmpty == true) product.coverImageUrl!,
            ...product.imageUrls,
          }.toList();
          return ListView(
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: images.isEmpty
                    ? ColoredBox(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        child: const Icon(Icons.shopping_bag_outlined, size: 80),
                      )
                    : PageView.builder(
                        itemCount: images.length,
                        onPageChanged: (index) => setState(() => _imageIndex = index),
                        itemBuilder: (context, index) => Image.network(
                          images[index],
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Center(
                            child: Icon(Icons.broken_image_outlined, size: 60),
                          ),
                        ),
                      ),
              ),
              if (images.length > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(images.length, (index) => Container(
                      width: 7,
                      height: 7,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: index == _imageIndex
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.outlineVariant,
                      ),
                    )),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(product.title, style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 10),
                    Text(
                      formatCurrencyAmount(price, product.currency, locale: Localizations.localeOf(context).toString()),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (product.variants.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Text(zh ? '选择规格' : 'Choose a variant',
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: product.variants.map((item) {
                          final selected = item.id == variant?.id;
                          final label = item.title
                              + (item.price == null
                                  ? ''
                                  : ' · ' + formatCurrencyAmount(item.price!, product.currency, locale: Localizations.localeOf(context).toString()))
                              + (!item.isActive
                                  ? (zh ? ' · 已停用' : ' · Unavailable')
                                  : item.stockQuantity == 0
                                      ? (zh ? ' · 缺货' : ' · Out of stock')
                                      : '');
                          return ChoiceChip(
                            label: Text(label),
                            selected: selected,
                            onSelected: item.isActive && item.stockQuantity > 0
                                ? (_) => setState(() => _selectedVariantId = item.id)
                                : null,
                          );
                        }).toList(),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Text(zh ? '库存：' + stock.toString() : 'Stock: ' + stock.toString()),
                    const Divider(height: 30),
                    Text(zh ? '商品介绍' : 'Description',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Text(product.description.isEmpty
                        ? (zh ? '暂无商品介绍' : 'No description provided')
                        : product.description),
                  ],
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: FutureBuilder<ShopProduct?>(
        future: _future,
        builder: (context, snapshot) {
          final product = snapshot.data;
          if (product == null) return const SizedBox.shrink();
          final variant = _selectedVariant(product);
          final stock = product.variants.isNotEmpty
              ? (variant?.stockQuantity ?? 0)
              : product.stockQuantity;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: stock > 0 && !_addingToCart
                      ? () => _add(product, variant)
                      : null,
                  icon: _addingToCart
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add_shopping_cart),
                  label: Text(_addingToCart
                      ? (zh ? '正在添加…' : 'Adding…')
                      : stock > 0
                          ? (zh ? '加入购物车' : 'Add to cart')
                          : (zh ? '暂时缺货' : 'Out of stock')),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
