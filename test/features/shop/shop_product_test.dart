import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/shop/data/shop_repository.dart';

void main() {
  group('ShopProduct', () {
    test('parses catalog fields and localized category labels', () {
      final product = ShopProduct.fromMap({
        'id': 'product-1',
        'title': 'Travel mug',
        'description': 'Steel mug',
        'currency': 'USD',
        'price': 19.5,
        'stock_quantity': 8,
      'image_urls': ['https://cdn.example.com/second.webp'],
        'cover_image_url': 'https://example.com/mug.jpg',
        'category': {'name_zh': '家居生活', 'name_en': 'Home & Living'},
      });
      expect(product.id, 'product-1');
      expect(product.price, 19.5);
      expect(product.categoryNameZh, '家居生活');
      expect(product.categoryNameEn, 'Home & Living');
    });
  });
}
