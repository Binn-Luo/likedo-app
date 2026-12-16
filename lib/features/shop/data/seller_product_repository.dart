import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../core/config/app_config.dart';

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
    final user = _client.auth.currentUser;
    if (!AppConfig.supabaseConfigured || user == null) return [];
    final rows = await _client.from('products')
      .select('id,title,description,currency,price,stock_quantity,status,cover_image_url,category_id,image_urls')
      .eq('seller_id', user.id)
      .order('created_at', ascending: false).limit(100);
    return rows.map(SellerProduct.fromMap).toList(growable: false);
  }

  Future<String> save({String? id, required Map<String,dynamic> values}) async {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    if (id == null) {
      final row = await _client.from('products').insert({...values, 'seller_id': user.id, 'status': 'draft'}).select('id').single();
      return row['id'] as String;
    }
    await _client.from('products').update({...values, 'updated_at': DateTime.now().toUtc().toIso8601String()})
      .eq('id', id).eq('seller_id', user.id);
    return id;
  }

  Future<List<String>> uploadProductImages({required String productId, required List<XFile> files}) async {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    final uploadedPaths = <String>[];
    final urls = <String>[];
    try {
      for (final file in files) {
        final fileSize = await file.length();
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
        final path = '${user.id}/${productId}/${const Uuid().v4()}.$extension';
        await _client.storage.from('product-media').uploadBinary(
          path, await file.readAsBytes(),
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );
        uploadedPaths.add(path);
        urls.add(_client.storage.from('product-media').getPublicUrl(path));
      }
      return urls;
    } catch (_) {
      if (uploadedPaths.isNotEmpty) {
        try { await _client.storage.from('product-media').remove(uploadedPaths); } catch (_) {}
      }
      rethrow;
    }
  }

  Future<void> saveImageUrls({required String productId, required List<String> imageUrls, String? coverImageUrl}) async {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    await _client.from('products').update({
      'image_urls': imageUrls,
      if (coverImageUrl != null) 'cover_image_url': coverImageUrl,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', productId).eq('seller_id', user.id);
  }

  Future<List<SellerProductVariant>> fetchVariants(String productId) async {
    final user = _client.auth.currentUser;
    if (user == null || !AppConfig.supabaseConfigured) return [];
    final ownedProduct = await _client.from('products')
        .select('id')
        .eq('id', productId)
        .eq('seller_id', user.id)
        .maybeSingle();
    if (ownedProduct == null || _client.auth.currentUser?.id != user.id) return [];
    final rows = await _client.from('product_variants')
      .select('id,product_id,title,sku,price,stock_quantity,is_active,product:products(currency)')
      .eq('product_id', productId).order('created_at');
    return rows.map(SellerProductVariant.fromMap).toList(growable: false);
  }

  Future<void> saveVariant({String? id, required String productId, required String title, String? sku, num? price, required int stockQuantity, required bool isActive}) async {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    final ownedProduct = await _client.from('products')
        .select('id')
        .eq('id', productId)
        .eq('seller_id', user.id)
        .maybeSingle();
    if (ownedProduct == null || _client.auth.currentUser?.id != user.id) {
      throw StateError('PRODUCT_NOT_OWNED');
    }
    final values = {
      'title': title.trim(), 'sku': sku?.trim().isEmpty == true ? null : sku?.trim(),
      'price': price, 'stock_quantity': stockQuantity, 'is_active': isActive,
    };
    if (id == null) {
      await _client.from('product_variants').insert({...values, 'product_id': productId});
    } else {
      await _client.from('product_variants').update(values).eq('id', id).eq('product_id', productId);
    }
  }

  Future<void> deleteVariant({required String id, required String productId}) async {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    final ownedProduct = await _client.from('products')
        .select('id')
        .eq('id', productId)
        .eq('seller_id', user.id)
        .maybeSingle();
    if (ownedProduct == null || _client.auth.currentUser?.id != user.id) {
      throw StateError('PRODUCT_NOT_OWNED');
    }
    await _client.from('product_variants').delete()
        .eq('id', id).eq('product_id', productId);
  }

  Future<void> setStatus(String id, String status) async {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    await _client.from('products').update({'status': status, 'updated_at': DateTime.now().toUtc().toIso8601String()})
      .eq('id', id).eq('seller_id', user.id);
  }

  Future<List<Map<String,dynamic>>> fetchCategories() async {
    if (!AppConfig.supabaseConfigured) return [];
    return await _client.from('product_categories').select('id,name_zh,name_en')
      .eq('is_active', true).order('sort_order');
  }
}
