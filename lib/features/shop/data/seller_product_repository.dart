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

class SellerProductRepository {
  SupabaseClient get _client => Supabase.instance.client;
  Future<List<SellerProduct>> fetchMine() async {
    if (!AppConfig.supabaseConfigured || _client.auth.currentUser == null) return [];
    final rows = await _client.from('products')
      .select('id,title,description,currency,price,stock_quantity,status,cover_image_url,category_id,image_urls')
      .eq('seller_id', _client.auth.currentUser!.id)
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
