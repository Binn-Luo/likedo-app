import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/shop_repository.dart';
import '../../../shared/utils/currency_format.dart';
import 'shop_search_delegate.dart';

class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key});
  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  final _repository = ShopRepository();
  final _scrollController = ScrollController();
  final _requestGuard = ShopCatalogRequestGuard();
  List<Map<String, dynamic>> _categories = [];
  List<ShopProduct> _products = [];
  String? _selectedCategory;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  bool _loadMoreError = false;
  String? _error;
  int _activeRequestVersion = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    _load();
  }

  void _handleScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.extentAfter < 500) {
      _loadMore();
    }
  }

  Future<void> _load({String? categoryId}) async {
    final requestVersion = _requestGuard.start();
    _activeRequestVersion = requestVersion;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _hasMore = true;
      _loadMoreError = false;
      _error = null;
      _selectedCategory = categoryId;
      _products = [];
    });
    try {
      final categories = await _repository.fetchCategories();
      final products = await _repository.fetchProducts(
        categoryId: categoryId,
        offset: 0,
      );
      if (!mounted || !_requestGuard.isCurrent(requestVersion)) return;
      setState(() {
        _categories = categories;
        _products = products;
        _hasMore = products.length == ShopRepository.defaultCatalogPageSize;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || !_requestGuard.isCurrent(requestVersion)) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore || _error != null) return;
    final requestVersion = _activeRequestVersion;
    final categoryId = _selectedCategory;
    final offset = _products.length;
    setState(() {
      _loadingMore = true;
      _loadMoreError = false;
    });
    try {
      final nextPage = await _repository.fetchProducts(
        categoryId: categoryId,
        offset: offset,
      );
      if (!mounted || !_requestGuard.isCurrent(requestVersion)) return;
      setState(() {
        _products = [..._products, ...nextPage];
        _hasMore = nextPage.length == ShopRepository.defaultCatalogPageSize;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || !_requestGuard.isCurrent(requestVersion)) return;
      setState(() {
        _loadingMore = false;
        _loadMoreError = true;
      });
    }
  }

  Future<void> _add(ShopProduct product) async {
    if (product.variants.isNotEmpty) {
      context.push('/shop/product/' + product.id);
      return;
    }
    final s = AppStrings.of(context);
    final signedIn = await requireSignIn(context, reason: 'add_to_cart');
    if (!signedIn || !mounted) return;
    final userId = AuthService.instance.currentUser?.id;
    if (userId == null) return;
    try {
      await _repository.addToCart(product.id);
      if (!mounted || AuthService.instance.currentUser?.id != userId) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(s.isZh ? '已加入购物车' : 'Added to cart'),
        action: SnackBarAction(label: s.isZh ? '查看' : 'View', onPressed: () => context.push('/shop/cart')),
      ));
    } catch (_) {
      if (!mounted || AuthService.instance.currentUser?.id != userId) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.isZh ? '添加失败，请稍后重试' : 'Could not add this item. Try again.')));
    }
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.isZh ? 'LikeDo 商城' : 'LikeDo Shop'), actions: [
        IconButton(tooltip: s.isZh ? '商家中心' : 'Seller center', onPressed: () => context.push('/shop/seller'), icon: const Icon(Icons.storefront_outlined)),
        IconButton(tooltip: s.isZh ? '搜索商品' : 'Search products', onPressed: () => showSearch(context: context, delegate: ShopSearchDelegate()), icon: const Icon(Icons.search)),
        IconButton(tooltip: s.isZh ? '购物车' : 'Cart', onPressed: () => context.push('/shop/cart'), icon: const Icon(Icons.shopping_cart_outlined)),
      ]),
      body: Column(children: [
        SizedBox(height: 54, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), children: [
          Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(s.isZh ? '全部' : 'All'), selected: _selectedCategory == null, onSelected: (_) => _load())),
          ..._categories.map((category) {
            final id = category['id'] as String;
            return Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(
              label: Text(s.isZh ? category['name_zh'] as String : category['name_en'] as String),
              selected: _selectedCategory == id, onSelected: (_) => _load(categoryId: id),
            ));
          }),
        ])),
        Expanded(child: RefreshIndicator(
          onRefresh: () => _load(categoryId: _selectedCategory),
          child: _loading ? const Center(child: CircularProgressIndicator())
            : _error != null ? ListView(children: [
                const SizedBox(height: 100),
                Center(child: Text(s.isZh ? '商城暂时无法加载' : 'Shop is unavailable')),
                Center(child: TextButton(onPressed: () => _load(categoryId: _selectedCategory), child: Text(s.isZh ? '重试' : 'Retry'))),
              ])
            : _products.isEmpty ? ListView(children: [
                const SizedBox(height: 110),
                Icon(Icons.storefront_outlined, size: 52, color: Theme.of(context).colorScheme.outline),
                const SizedBox(height: 12),
                Center(child: Text(s.isZh ? '暂无在售商品' : 'No products yet')),
                Center(child: Text(s.isZh ? '商品上架后会显示在这里。' : 'Published products will appear here.')),
              ])
            : GridView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.all(12),
                physics: const AlwaysScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: .68),
                itemCount: _products.length + (_hasMore || _loadingMore || _loadMoreError ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == _products.length) {
                    return Center(
                      child: _loadMoreError
                          ? TextButton(onPressed: _loadMore, child: Text(s.isZh ? '加载失败，点击重试' : 'Load failed. Tap to retry'))
                          : _loadingMore
                              ? const CircularProgressIndicator()
                              : const SizedBox.shrink(),
                    );
                  }
                  final product = _products[index];
                  return Card(clipBehavior: Clip.antiAlias, child: InkWell(onTap: () => context.push('/shop/product/' + product.id), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: SizedBox(width: double.infinity, child: product.coverImageUrl == null
                      ? ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHighest, child: const Icon(Icons.shopping_bag_outlined, size: 42))
                      : Image.network(product.coverImageUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_outlined))))),
                    Padding(padding: const EdgeInsets.fromLTRB(10, 8, 10, 0), child: Text(product.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
                    Padding(padding: const EdgeInsets.fromLTRB(10, 4, 10, 8), child: Row(children: [
                      Expanded(child: Text(formatCurrencyAmount(product.price, product.currency, locale: Localizations.localeOf(context).toString()), style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700))),
                      IconButton(visualDensity: VisualDensity.compact, tooltip: product.variants.isNotEmpty
                          ? (s.isZh ? '选择规格' : 'Choose options')
                          : (s.isZh ? '加入购物车' : 'Add to cart'),
                      onPressed: product.hasPurchasableStock ? () => _add(product) : null,
                      icon: Icon(product.variants.isNotEmpty ? Icons.tune : Icons.add_shopping_cart, size: 20)),
                    ])),
                  ])));
                },
              ),
        )),
      ]),
    );
  }
}
