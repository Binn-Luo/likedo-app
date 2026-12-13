import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/shop/data/address_repository.dart';

void main() {
  group('CustomerAddress', () {
    test('maps private delivery address fields', () {
      final address = CustomerAddress.fromMap({
        'id': 'address-1',
        'recipient_name': 'Alex',
        'phone': '+886900000000',
        'country_code': 'TW',
        'city': 'Taipei',
        'address_line1': 'No. 10, Example Road',
        'is_default': true,
      });
      expect(address.id, 'address-1');
      expect(address.countryCode, 'TW');
      expect(address.isDefault, isTrue);
      expect(address.stateRegion, isNull);
    });

    test('serializes optional address values without inventing data', () {
      const address = CustomerAddress(
        id: 'address-1', recipientName: 'Alex', phone: '+886900000000',
        countryCode: 'TW', city: 'Taipei', addressLine1: 'No. 10',
        isDefault: false,
      );
      final values = address.toMap();
      expect(values['country_code'], 'TW');
      expect(values['state_region'], isNull);
      expect(values['postal_code'], isNull);
    });
  });
}
