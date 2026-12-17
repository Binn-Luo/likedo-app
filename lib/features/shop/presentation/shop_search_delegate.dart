import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/l10n/app_strings.dart';
import '../data/shop_repository.dart';
import '../../../shared/utils/currency_format.dart';

class ShopSearchDelegate extends SearchDelegate<void> {
  final _repository = ShopRepository();
  @override
  String get searchFieldLabel => 'Search products / 搜索商品';
  @override
  List<Widget>? buildActions(BuildContext context) => [
    IconButton(onPressed: () { query = ''; showSuggestions(context); }, icon: const Icon(Icons.clear)),
  ];
  @override
  Widget? buildLeading(BuildContext context) => IconButton(onPressed: () => close(context, null), icon: const Icon(Icons.arrow_back));
  @override
  Widget buildResults(BuildContext context) => _results(context);
  @override
  Widget buildSuggestions(BuildContext context) => query.trim().isEmpty
    ? Center(child: Text(AppStrings.of(context).isZh ? '输入商品名称开始搜索' : 'Enter a product name to search'))
    : _results(context);

  Widget _results(BuildContext context) => FutureBuilder(
    future: _repository.searchProducts(query),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      final products = snapshot.data ?? [];
      if (products.isEmpty) return Center(child: Text(AppStrings.of(context).isZh ? '没有找到商品' : 'No products found'));
      return ListView.separated(
        itemCount: products.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final product = products[index];
          return ListTile(
            leading: SizedBox(width: 54, height: 54, child: product.coverImageUrl == null
              ? const Icon(Icons.shopping_bag_outlined)
              : Image.network(product.coverImageUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined))),
            title: Text(product.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(formatCurrencyAmount(product.price, product.currency, locale: Localizations.localeOf(context).toString())),
            onTap: () { close(context, null); context.push('/shop/product/' + product.id); },
          );
        },
      );
    },
  );
}
