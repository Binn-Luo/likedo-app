import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/shop/data/seller_product_repository.dart';

void main() {
  test('maps seller product status, stock and category', () {
    final product = SellerProduct.fromMap({
      'id': 'product-1', 'title': 'Tea set', 'description': 'Ceramic',
      'currency': 'USD', 'price': 42.5, 'stock_quantity': 12,
      'status': 'draft', 'category_id': 'category-1',
      'image_urls': ['https://cdn.example.com/a.webp'],
    });
    expect(product.title, 'Tea set');
    expect(product.status, 'draft');
    expect(product.stockQuantity, 12);
    expect(product.categoryId, 'category-1');
    expect(product.imageUrls, ['https://cdn.example.com/a.webp']);
  });

  test('maps product SKU variant stock and optional price', () {
    final variant = SellerProductVariant.fromMap({
      'id': 'variant-1', 'product_id': 'product-1', 'title': 'Blue / Large',
      'sku': 'BLUE-L', 'price': null, 'stock_quantity': 7, 'is_active': true,
    });
    expect(variant.title, 'Blue / Large');
    expect(variant.sku, 'BLUE-L');
    expect(variant.price, isNull);
    expect(variant.stockQuantity, 7);
    expect(variant.isActive, isTrue);
  });
}
