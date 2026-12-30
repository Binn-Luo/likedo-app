import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../core/config/app_config.dart';
import '../../../core/auth/auth_service.dart';

class SellerProduct {
  const SellerProduct({required this.id, required this.title, required this.description, required this.currency, required this.price, required this.stockQuantity, required this.status, this.coverImageUrl, this.categoryId, this.imageUrls = const []});
  final String id, title, description, currency, status;
  final num price;
  final int stockQuantity;
  final String? coverImageUrl, categoryId;
  final List<String> imageUrls;

  factory SellerProduct.fromMap(Map<String,dynamic> row) => SellerProduct(
    id: row['id'] as String, title: row['title'] as String? ?? '',
    description: row['description'] as String? ?? '', currency: (row['currency'] as String? ?? 'USD').trim(),
    price: row['price'] as num? ?? 0, stockQuantity: row['stock_quantity'] as int? ?? 0,
    status: row['status'] as String? ?? 'draft', coverImageUrl: row['cover_image_url'] as String?,
    categoryId: row['category_id'] as String?,
    imageUrls: (row['image_urls'] as List<dynamic>? ?? const []).whereType<String>().toList(growable: false),
  );
}

class SellerProductVariant {
  const SellerProductVariant({required this.id, required this.productId, required this.title, required this.currency, this.sku, this.price, required this.stockQuantity, required this.isActive});
  final String id, productId, title, currency;
  final String? sku;
  final num? price;
  final int stockQuantity;
  final bool isActive;
  factory SellerProductVariant.fromMap(Map<String,dynamic> row) => SellerProductVariant(
    id: row['id'] as String, productId: row['product_id'] as String,
    title: row['title'] as String? ?? '', currency: (row['product'] as Map<String, dynamic>?)?['currency'] as String? ?? 'USD', sku: row['sku'] as String?,
    price: row['price'] as num?, stockQuantity: row['stock_quantity'] as int? ?? 0,
    isActive: row['is_active'] as bool? ?? true,
  );
}

class SellerProductRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Future<List<SellerProduct>> fetchMine() async {
    if (!AppConfig.supabaseConfigured) return [];
    final session = AuthService.instance.sessionSnapshot;
    final user = _client.auth.currentUser;
    if (user == null) return [];
    _ensureCurrentSession(session, user.id);
    final rows = await _client.from('products')
      .select('id,title,description,currency,price,stock_quantity,status,cover_image_url,category_id,image_urls')
      .eq('seller_id', user.id)
      .order('created_at', ascending: false).limit(100);
    _ensureCurrentSession(session, user.id);
    return rows.map(SellerProduct.fromMap).toList(growable: false);
  }

  Future<String> save({String? id, required Map<String,dynamic> values}) async {
    final session = AuthService.instance.sessionSnapshot;
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    _ensureCurrentSession(session, user.id);
    if (id == null) {
      final row = await _client.from('products')
        .insert({...values, 'seller_id': user.id, 'status': 'draft'})
        .select('id').single();
      _ensureCurrentSession(session, user.id);
      return row['id'] as String;
    }
    await _client.from('products')
      .update({...values, 'updated_at': DateTime.now().toUtc().toIso8601String()})
      .eq('id', id).eq('seller_id', user.id);
    _ensureCurrentSession(session, user.id);
    return id;
  }

  Future<List<String>> uploadProductImages({required String productId, required List<XFile> files}) async {
    final session = AuthService.instance.sessionSnapshot;
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    _ensureCurrentSession(session, user.id);
    final uploadedPaths = <String>[];
    final urls = <String>[];
    try {
      for (final file in files) {
        final fileSize = await file.length();
        _ensureCurrentSession(session, user.id);
        if (fileSize <= 0 || fileSize > 10 * 1024 * 1024) {
          throw StateError('Product images must be between 1 byte and 10 MB');
        }
        final extension = file.name.contains('.') ? file.name.split('.').last.toLowerCase() : 'jpg';
        final mimeType = file.mimeType ?? switch (extension) {
          'png' => 'image/png',
          'webp' => 'image/webp',
          _ => 'image/jpeg',
        };
        if (!['image/jpeg','image/png','image/webp'].contains(mimeType)) {
          throw StateError('Only JPEG, PNG and WebP images are supported');
        }
        final bytes = await file.readAsBytes();
        _ensureCurrentSession(session, user.id);
        final path = '${user.id}/${productId}/${const Uuid().v4()}.$extension';
        await _client.storage.from('product-media').uploadBinary(
          path, bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );
        uploadedPaths.add(path);
        _ensureCurrentSession(session, user.id);
        urls.add(_client.storage.from('product-media').getPublicUrl(path));
      }
      _ensureCurrentSession(session, user.id);
      return urls;
    } catch (_) {
      // Never attempt cleanup with a later account's credentials. Owner-scoped
      // recovery for abandoned product-media objects remains a separate task.
      if (uploadedPaths.isNotEmpty &&
          AuthService.instance.isCurrentSession(session)) {
        try { await _client.storage.from('product-media').remove(uploadedPaths); } catch (_) {}
      }
      rethrow;
    }
  }

  Future<void> saveImageUrls({required String productId, required List<String> imageUrls, String? coverImageUrl}) async {
    final session = AuthService.instance.sessionSnapshot;
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    _ensureCurrentSession(session, user.id);
    await _client.from('products').update({
      'image_urls': imageUrls,
      if (coverImageUrl != null) 'cover_image_url': coverImageUrl,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', productId).eq('seller_id', user.id);
    _ensureCurrentSession(session, user.id);
  }

  Future<List<SellerProductVariant>> fetchVariants(String productId) async {
    if (!AppConfig.supabaseConfigured) return [];
    final session = AuthService.instance.sessionSnapshot;
    final user = _client.auth.currentUser;
    if (user == null) return [];
    _ensureCurrentSession(session, user.id);
    final ownedProduct = await _client.from('products')
      .select('id').eq('id', productId).eq('seller_id', user.id).maybeSingle();
    _ensureCurrentSession(session, user.id);
    if (ownedProduct == null) return [];
    final rows = await _client.from('product_variants')
      .select('id,product_id,title,sku,price,stock_quantity,is_active,product:products(currency)')
      .eq('product_id', productId).order('created_at');
    _ensureCurrentSession(session, user.id);
    return rows.map(SellerProductVariant.fromMap).toList(growable: false);
  }

  Future<void> saveVariant({String? id, required String productId, required String title, String? sku, num? price, required int stockQuantity, required bool isActive}) async {
    final session = AuthService.instance.sessionSnapshot;
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    _ensureCurrentSession(session, user.id);
    final ownedProduct = await _client.from('products')
      .select('id').eq('id', productId).eq('seller_id', user.id).maybeSingle();
    _ensureCurrentSession(session, user.id);
    if (ownedProduct == null) throw StateError('PRODUCT_NOT_OWNED');
    final values = {
      'title': title.trim(), 'sku': sku?.trim().isEmpty == true ? null : sku?.trim(),
      'price': price, 'stock_quantity': stockQuantity, 'is_active': isActive,
    };
    if (id == null) {
      await _client.from('product_variants').insert({...values, 'product_id': productId});
    } else {
      await _client.from('product_variants').update(values).eq('id', id).eq('product_id', productId);
    }
    _ensureCurrentSession(session, user.id);
  }

  Future<void> deleteVariant({required String id, required String productId}) async {
    final session = AuthService.instance.sessionSnapshot;
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    _ensureCurrentSession(session, user.id);
    final ownedProduct = await _client.from('products')
      .select('id').eq('id', productId).eq('seller_id', user.id).maybeSingle();
    _ensureCurrentSession(session, user.id);
    if (ownedProduct == null) throw StateError('PRODUCT_NOT_OWNED');
    await _client.from('product_variants').delete()
      .eq('id', id).eq('product_id', productId);
    _ensureCurrentSession(session, user.id);
  }

  Future<void> setStatus(String id, String status) async {
    final session = AuthService.instance.sessionSnapshot;
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    _ensureCurrentSession(session, user.id);
    await _client.from('products')
      .update({'status': status, 'updated_at': DateTime.now().toUtc().toIso8601String()})
      .eq('id', id).eq('seller_id', user.id);
    _ensureCurrentSession(session, user.id);
  }

  Future<List<Map<String,dynamic>>> fetchCategories() async {
    if (!AppConfig.supabaseConfigured) return [];
    return await _client.from('product_categories').select('id,name_zh,name_en')
      .eq('is_active', true).order('sort_order');
  }

  void _ensureCurrentSession(AuthSessionSnapshot session, String userId) {
    if (session.userId != userId ||
        !AuthService.instance.isCurrentSession(session)) {
      throw StateError('The signed-in account changed. Please retry.');
    }
  }
}
