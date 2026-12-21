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
      expect(product.imageUrls, ['https://cdn.example.com/second.webp']);
      expect(product.hasPurchasableStock, isTrue);
    });

    test('parses active SKU variants and variant-specific stock', () {
      final product = ShopProduct.fromMap({
        'id': 'product-2',
        'title': 'T-shirt',
        'description': '',
        'currency': 'USD',
        'price': 20,
        'stock_quantity': 100,
        'product_variants': [
          {
            'id': 'variant-s',
            'title': 'Small / Black',
            'sku': 'TS-S-BLK',
            'price': 22,
            'stock_quantity': 4,
          },
        ],
      });
      expect(product.variants, hasLength(1));
      expect(product.variants.single.sku, 'TS-S-BLK');
      expect(product.variants.single.price, 22);
      expect(product.variants.single.stockQuantity, 4);
      expect(product.variants.single.isActive, isTrue);
      expect(product.hasPurchasableStock, isTrue);
    });

    test('preserves inactive SKU state from the database', () {
      final variant = ShopProductVariant.fromMap({
        'id': 'variant-disabled',
        'title': 'Disabled option',
        'stock_quantity': 12,
        'is_active': false,
      });

      expect(variant.isActive, isFalse);
    });

    test('uses selected SKU price and stock in cart item', () {
      final item = ShopCartItem.fromMap({
        'id': 'cart-1',
        'quantity': 2,
        'variant_id': 'variant-s',
        'products': {
          'id': 'product-2',
          'title': 'T-shirt',
          'description': '',
          'currency': 'USD',
          'price': 20,
          'stock_quantity': 100,
        },
        'product_variants': {
          'id': 'variant-s',
          'title': 'Small / Black',
          'sku': 'TS-S-BLK',
          'price': 22,
          'stock_quantity': 4,
          'is_active': true,
        },
      });
      expect(item.variantTitle, 'Small / Black');
      expect(item.variantSku, 'TS-S-BLK');
      expect(item.unitPrice, 22);
      expect(item.stockQuantity, 4);
      expect(item.variantUnavailable, isFalse);
    });

    test('marks inactive SKU cart items unavailable', () {
      final item = ShopCartItem.fromMap({
        'id': 'cart-inactive',
        'quantity': 1,
        'variant_id': 'variant-old',
        'products': {
          'id': 'product-2',
          'title': 'T-shirt',
          'description': '',
          'currency': 'USD',
          'price': 20,
          'stock_quantity': 100,
        },
        'product_variants': {
          'id': 'variant-old',
          'title': 'Old SKU',
          'sku': 'OLD-1',
          'price': 22,
          'stock_quantity': 8,
          'is_active': false,
        },
      });

      expect(item.variantUnavailable, isTrue);
      expect(item.stockQuantity, 0);
    });

    test('does not advertise a variant product with no purchasable SKU', () {
      final product = ShopProduct.fromMap({
        'id': 'product-3',
        'title': 'Unavailable item',
        'description': '',
        'currency': 'USD',
        'price': 10,
        'stock_quantity': 99,
        'product_variants': [
          {'id': 'v1', 'title': 'Disabled', 'stock_quantity': 20, 'is_active': false},
          {'id': 'v2', 'title': 'Sold out', 'stock_quantity': 0, 'is_active': true},
        ],
      });
      expect(product.hasPurchasableStock, isFalse);
    });
  });

  test('does not advertise inactive products even when stock remains', () {
    final simpleProduct = ShopProduct.fromMap({
      'id': 'product-inactive',
      'title': 'Hidden product',
      'description': '',
      'currency': 'USD',
      'price': 12,
      'stock_quantity': 8,
      'status': 'inactive',
    });
    final variantProduct = ShopProduct.fromMap({
      'id': 'product-inactive-variants',
      'title': 'Hidden variant product',
      'description': '',
      'currency': 'USD',
      'price': 12,
      'stock_quantity': 0,
      'status': 'inactive',
      'product_variants': [
        {'id': 'variant-active', 'title': 'In stock', 'stock_quantity': 5},
      ],
    });

    expect(simpleProduct.hasPurchasableStock, isFalse);
    expect(variantProduct.hasPurchasableStock, isFalse);
  });
}
