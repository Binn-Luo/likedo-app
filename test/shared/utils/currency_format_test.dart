import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/shared/utils/currency_format.dart';

void main() {
  group('formatCurrencyAmount', () {
    test('uses two fractional digits for USD', () {
      expect(
        formatCurrencyAmount(1234.5, 'USD', locale: 'en_US'),
        'USD 1,234.50',
      );
    });

    test('uses zero fractional digits for JPY', () {
      expect(
        formatCurrencyAmount(1234, 'JPY', locale: 'en_US'),
        'JPY 1,234',
      );
    });

    test('uses three fractional digits for KWD', () {
      expect(
        formatCurrencyAmount(12.345, 'KWD', locale: 'en_US'),
        'KWD 12.345',
      );
    });

    test('does not silently assume two decimals for malformed codes', () {
      expect(formatCurrencyAmount(12.3456, 'US'), 'US 12.3456');
    });
  });
}
