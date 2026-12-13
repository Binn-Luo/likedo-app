import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/app_config.dart';

class ShopProduct {
  const ShopProduct({required this.id, required this.title, required this.description, required this.currency, required this.price, required this.stockQuantity, this.coverImageUrl, this.categoryNameZh, this.categoryNameEn, this.imageUrls = const []});
  final String id, title, description, currency;
  final num price;
  final int stockQuantity;
  final String? coverImageUrl, categoryNameZh, categoryNameEn;
  final List<String> imageUrls;

  factory ShopProduct.fromMap(Map<String, dynamic> row) {
    final category = row['category'] as Map<String, dynamic>?;
    return ShopProduct(
      id: row['id'] as String,
      title: row['title'] as String? ?? '',
      description: row['description'] as String? ?? '',
      currency: (row['currency'] as String? ?? 'USD').trim(),
      price: row['price'] as num? ?? 0,
      stockQuantity: row['stock_quantity'] as int? ?? 0,
      coverImageUrl: row['cover_image_url'] as String?,
      imageUrls: (row['image_urls'] as List<dynamic>? ?? const []).whereType<String>().toList(growable: false),
      categoryNameZh: category?['name_zh'] as String?,
      categoryNameEn: category?['name_en'] as String?,
    );
  }
}

class ShopCartItem {
  const ShopCartItem({required this.id, required this.quantity, required this.product});
  final String id;
  final int quantity;
  final ShopProduct product;
  factory ShopCartItem.fromMap(Map<String, dynamic> row) => ShopCartItem(
    id: row['id'] as String,
    quantity: row['quantity'] as int? ?? 1,
    product: ShopProduct.fromMap(row['products'] as Map<String, dynamic>),
  );
}

class ShopRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Future<List<ShopProduct>> fetchProducts({String? categoryId}) async {
    if (!AppConfig.supabaseConfigured) return [];
    var query = _client.from('products').select('id,title,description,currency,price,stock_quantity,cover_image_url,image_urls,category:product_categories(name_zh,name_en)').eq('status', 'active');
    if (categoryId != null) query = query.eq('category_id', categoryId);
    final rows = await query.order('created_at', ascending: false).limit(40);
    return rows.map(ShopProduct.fromMap).toList(growable: false);
  }

  Future<ShopProduct?> fetchProduct(String productId) async {
    if (!AppConfig.supabaseConfigured) return null;
    final row = await _client.from('products')
        .select('id,title,description,currency,price,stock_quantity,cover_image_url,image_urls,category:product_categories(name_zh,name_en)')
        .eq('id', productId).eq('status', 'active').maybeSingle();
    return row == null ? null : ShopProduct.fromMap(row);
  }

  Future<List<ShopProduct>> searchProducts(String queryText) async {
    if (!AppConfig.supabaseConfigured || queryText.trim().isEmpty) return [];
    final rows = await _client.from('products')
        .select('id,title,description,currency,price,stock_quantity,cover_image_url,image_urls,category:product_categories(name_zh,name_en)')
        .eq('status', 'active').ilike('title', '%${queryText.trim()}%')
        .order('created_at', ascending: false).limit(30);
    return rows.map(ShopProduct.fromMap).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchCategories() async {
    if (!AppConfig.supabaseConfigured) return [];
    return await _client.from('product_categories').select('id,slug,name_zh,name_en').eq('is_active', true).order('sort_order');
  }

  Future<void> addToCart(String productId) async {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    final existing = await _client.from('cart_items').select('id,quantity').eq('user_id', user.id).eq('product_id', productId).isFilter('variant_id', null).maybeSingle();
    if (existing != null) {
      await _client.from('cart_items').update({
        'quantity': ((existing['quantity'] as int? ?? 1) + 1).clamp(1, 99),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', existing['id'] as String);
    } else {
      await _client.from('cart_items').insert({'user_id': user.id, 'product_id': productId, 'quantity': 1});
    }
  }

  Future<List<ShopCartItem>> fetchCart() async {
    final user = _client.auth.currentUser;
    if (user == null || !AppConfig.supabaseConfigured) return [];
    final rows = await _client.from('cart_items').select('id,quantity,products!inner(id,title,description,currency,price,stock_quantity,cover_image_url,image_urls,category:product_categories(name_zh,name_en))').eq('user_id', user.id).order('updated_at', ascending: false);
    return rows.map((row) => ShopCartItem.fromMap(row)).toList(growable: false);
  }

  Future<void> setQuantity(String itemId, int quantity) async {
    if (quantity < 1) return removeFromCart(itemId);
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    await _client.from('cart_items').update({'quantity': quantity.clamp(1, 99), 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', itemId).eq('user_id', user.id);
  }

  Future<void> removeFromCart(String itemId) async {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    await _client.from('cart_items').delete().eq('id', itemId).eq('user_id', user.id);
  }
}
