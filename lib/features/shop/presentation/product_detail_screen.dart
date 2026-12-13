import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/shop_repository.dart';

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
  @override
  void initState() { super.initState(); _future = _repository.fetchProduct(widget.productId); }

  Future<void> _add(ShopProduct product) async {
    final s = AppStrings.of(context);
    final allowed = await requireSignIn(context, reason: 'add_to_cart');
    if (!allowed || !mounted) return;
    try {
      await _repository.addToCart(product.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(s.isZh ? '已加入购物车' : 'Added to cart'),
        action: SnackBarAction(label: s.isZh ? '查看购物车' : 'View cart', onPressed: () => context.push('/shop/cart')),
      ));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.isZh ? '添加失败，请重试' : 'Could not add item')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.isZh ? '商品详情' : 'Product details')),
      body: FutureBuilder<ShopProduct?>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          final product = snapshot.data;
          if (snapshot.hasError || product == null) return Center(child: Text(s.isZh ? '商品不存在或已下架' : 'Product unavailable'));
          final images = <String>{if (product.coverImageUrl?.isNotEmpty == true) product.coverImageUrl!, ...product.imageUrls}.toList();
          return ListView(children: [
            AspectRatio(aspectRatio: 1, child: images.isEmpty
              ? ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHighest, child: const Icon(Icons.shopping_bag_outlined, size: 80))
              : PageView.builder(
                  itemCount: images.length,
                  onPageChanged: (index) => setState(() => _imageIndex = index),
                  itemBuilder: (context, index) => Image.network(images[index], fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_outlined, size: 60))),
                )),
            if (images.length > 1)
              Padding(padding: const EdgeInsets.only(top: 10), child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(images.length, (index) => Container(
                  width: 7, height: 7, margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(shape: BoxShape.circle, color: index == _imageIndex
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outlineVariant),
                )),
              )),
            Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(product.title, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 10),
              Text(product.currency + ' ' + product.price.toStringAsFixed(2), style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Text(s.isZh ? '库存：' + product.stockQuantity.toString() : 'Stock: ' + product.stockQuantity.toString()),
              const Divider(height: 30),
              Text(s.isZh ? '商品介绍' : 'Description', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(product.description.isEmpty ? (s.isZh ? '暂无商品介绍' : 'No description provided') : product.description),
            ])),
          ]);
        },
      ),
      bottomNavigationBar: FutureBuilder<ShopProduct?>(
        future: _future,
        builder: (context, snapshot) {
          final product = snapshot.data;
          if (product == null) return const SizedBox.shrink();
          return SafeArea(child: Padding(padding: const EdgeInsets.all(14), child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: product.stockQuantity > 0 ? () => _add(product) : null,
              icon: const Icon(Icons.add_shopping_cart),
              label: Text(product.stockQuantity > 0 ? (s.isZh ? '加入购物车' : 'Add to cart') : (s.isZh ? '暂时缺货' : 'Out of stock')),
            ),
          )));
        },
      ),
    );
  }
}
