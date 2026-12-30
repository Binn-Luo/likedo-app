import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/app_config.dart';
import '../../../core/auth/auth_service.dart';

/// Tracks the newest catalog request so slower responses cannot overwrite
/// products from a category the user selected more recently.
class ShopCatalogRequestGuard {
  int _version = 0;

  int start() => ++_version;

  bool isCurrent(int version) => version == _version;
}

class ShopProductVariant {
  const ShopProductVariant({
    required this.id,
    required this.title,
    required this.stockQuantity,
    this.sku,
    this.price,
    this.isActive = true,
  });

  final String id;
  final String title;
  final String? sku;
  final num? price;
  final int stockQuantity;
  final bool isActive;

  factory ShopProductVariant.fromMap(Map<String, dynamic> row) =>
      ShopProductVariant(
        id: row['id'] as String,
        title: row['title'] as String? ?? '',
        sku: row['sku'] as String?,
        price: row['price'] as num?,
        stockQuantity: row['stock_quantity'] as int? ?? 0,
        isActive: row['is_active'] as bool? ?? true,
      );
}

class ShopProduct {
  const ShopProduct({
    required this.id,
    required this.title,
    required this.description,
    required this.currency,
    required this.price,
    required this.stockQuantity,
    this.coverImageUrl,
    this.categoryNameZh,
    this.categoryNameEn,
    this.imageUrls = const [],
    this.variants = const [],
    this.status = 'active',
  });

  final String id, title, description, currency;
  final num price;
  final int stockQuantity;
  final String? coverImageUrl, categoryNameZh, categoryNameEn;
  final List<String> imageUrls;
  final List<ShopProductVariant> variants;
  final String status;

  bool get hasPurchasableStock => variants.isEmpty
      ? stockQuantity > 0
      : variants.any((variant) => variant.isActive && variant.stockQuantity > 0);

  factory ShopProduct.fromMap(Map<String, dynamic> row) {
    final category = row['category'] as Map<String, dynamic>?;
    final variants = (row['product_variants'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((item) => ShopProductVariant.fromMap(Map<String, dynamic>.from(item)))
        .toList(growable: false);
    return ShopProduct(
      id: row['id'] as String,
      title: row['title'] as String? ?? '',
      description: row['description'] as String? ?? '',
      currency: (row['currency'] as String? ?? 'USD').trim(),
      price: row['price'] as num? ?? 0,
      stockQuantity: row['stock_quantity'] as int? ?? 0,
      coverImageUrl: row['cover_image_url'] as String?,
      imageUrls: (row['image_urls'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(growable: false),
      categoryNameZh: category?['name_zh'] as String?,
      categoryNameEn: category?['name_en'] as String?,
      variants: variants,
      status: row['status'] as String? ?? 'active',
    );
  }
}

class ShopCartItem {
  const ShopCartItem({
    required this.id,
    required this.quantity,
    required this.product,
    this.variantId,
    this.variantTitle,
    this.variantSku,
    this.variantPrice,
    this.variantStockQuantity,
    this.variantIsActive,
  });

  final String id;
  final int quantity;
  final ShopProduct product;
  final String? variantId, variantTitle, variantSku;
  final num? variantPrice;
  final int? variantStockQuantity;
  final bool? variantIsActive;

  num get unitPrice => variantPrice ?? product.price;
  bool get variantUnavailable => product.status != 'active' ||
      (variantId != null && (variantTitle == null || variantIsActive != true));
  int get stockQuantity =>
      variantUnavailable ? 0 : (variantStockQuantity ?? product.stockQuantity);

  factory ShopCartItem.fromMap(Map<String, dynamic> row) {
    final variant = row['product_variants'] as Map<String, dynamic>?;
    return ShopCartItem(
      id: row['id'] as String,
      quantity: row['quantity'] as int? ?? 1,
      product: ShopProduct.fromMap(row['products'] as Map<String, dynamic>),
      variantId: row['variant_id'] as String?,
      variantTitle: variant?['title'] as String?,
      variantSku: variant?['sku'] as String?,
      variantPrice: variant?['price'] as num?,
      variantStockQuantity: variant?['stock_quantity'] as int?,
      variantIsActive: variant?['is_active'] as bool?,
    );
  }
}

class ShopRepository {
  SupabaseClient get _client => Supabase.instance.client;

  static const int defaultCatalogPageSize = 24;

  Future<List<ShopProduct>> fetchProducts({
    String? categoryId,
    int offset = 0,
    int limit = defaultCatalogPageSize,
  }) async {
    if (!AppConfig.supabaseConfigured) return [];
    if (offset < 0 || limit < 1) {
      throw ArgumentError('Catalog offset must be non-negative and limit positive.');
    }
    var query = _client.from('products')
        .select('id,title,description,currency,price,stock_quantity,cover_image_url,image_urls,category:product_categories(name_zh,name_en),product_variants(id,title,sku,price,stock_quantity,is_active)')
        .eq('status', 'active');
    if (categoryId != null) query = query.eq('category_id', categoryId);
    final rows = await query
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);
    return rows.map(ShopProduct.fromMap).toList(growable: false);
  }

  Future<ShopProduct?> fetchProduct(String productId) async {
    if (!AppConfig.supabaseConfigured) return null;
    final row = await _client.from('products')
        .select('id,title,description,currency,price,stock_quantity,cover_image_url,image_urls,category:product_categories(name_zh,name_en),product_variants(id,title,sku,price,stock_quantity,is_active)')
        .eq('id', productId)
        .eq('status', 'active')
        .maybeSingle();
    return row == null ? null : ShopProduct.fromMap(row);
  }

  Future<List<ShopProduct>> searchProducts(String queryText) async {
    if (!AppConfig.supabaseConfigured || queryText.trim().isEmpty) return [];
    final rows = await _client.from('products')
        .select('id,title,description,currency,price,stock_quantity,cover_image_url,image_urls,category:product_categories(name_zh,name_en),product_variants(id,title,sku,price,stock_quantity,is_active)')
        .eq('status', 'active')
        .ilike('title', '%${queryText.trim()}%')
        .order('created_at', ascending: false)
        .limit(30);
    return rows.map(ShopProduct.fromMap).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchCategories() async {
    if (!AppConfig.supabaseConfigured) return [];
    return await _client.from('product_categories')
        .select('id,slug,name_zh,name_en')
        .eq('is_active', true)
        .order('sort_order');
  }

  Future<void> addToCart(String productId, {String? variantId}) async {
    final session = AuthService.instance.sessionSnapshot;
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    _ensureCurrentCartSession(session, user.id);

    var query = _client.from('cart_items')
        .select('id,quantity')
        .eq('user_id', user.id)
        .eq('product_id', productId);
    query = variantId == null
        ? query.isFilter('variant_id', null)
        : query.eq('variant_id', variantId);
    final existing = await query.maybeSingle();
    _ensureCurrentCartSession(session, user.id);

    if (existing != null) {
      await _client.from('cart_items').update({
        'quantity': ((existing['quantity'] as int? ?? 1) + 1).clamp(1, 99),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', existing['id'] as String).eq('user_id', user.id);
    } else {
      await _client.from('cart_items').insert({
        'user_id': user.id,
        'product_id': productId,
        'variant_id': variantId,
        'quantity': 1,
      });
    }
    _ensureCurrentCartSession(session, user.id);
  }

  Future<List<ShopCartItem>> fetchCart() async {
    if (!AppConfig.supabaseConfigured) return [];
    final session = AuthService.instance.sessionSnapshot;
    final user = _client.auth.currentUser;
    if (user == null) return [];
    _ensureCurrentCartSession(session, user.id);
    final rows = await _client.from('cart_items')
        .select('id,quantity,variant_id,products!inner(id,title,description,currency,price,stock_quantity,status,cover_image_url,image_urls,category:product_categories(name_zh,name_en)),product_variants(id,title,sku,price,stock_quantity,is_active)')
        .eq('user_id', user.id)
        .order('updated_at', ascending: false);
    _ensureCurrentCartSession(session, user.id);
    return rows.map(ShopCartItem.fromMap).toList(growable: false);
  }

  Future<void> setQuantity(String itemId, int quantity) async {
    if (quantity < 1) return removeFromCart(itemId);
    final session = AuthService.instance.sessionSnapshot;
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    _ensureCurrentCartSession(session, user.id);
    await _client.from('cart_items').update({
      'quantity': quantity.clamp(1, 99),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', itemId).eq('user_id', user.id);
    _ensureCurrentCartSession(session, user.id);
  }

  Future<void> removeFromCart(String itemId) async {
    final session = AuthService.instance.sessionSnapshot;
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    _ensureCurrentCartSession(session, user.id);
    await _client.from('cart_items').delete()
        .eq('id', itemId)
        .eq('user_id', user.id);
    _ensureCurrentCartSession(session, user.id);
  }

  void _ensureCurrentCartSession(AuthSessionSnapshot session, String userId) {
    if (session.userId != userId ||
        !AuthService.instance.isCurrentSession(session)) {
      throw StateError('The signed-in account changed. Please retry.');
    }
  }
}
