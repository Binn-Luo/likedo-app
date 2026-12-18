import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/nearby/data/nearby_location_service.dart';

void main() {
  group('NearbyLocationService privacy grid', () {
    test('rounds coordinates to two decimal places', () {
      expect(
        NearbyLocationService.roundToPrivacyGrid(1.352812),
        1.35,
      );
      expect(
        NearbyLocationService.roundToPrivacyGrid(103.819923),
        103.82,
      );
    });

    test('keeps negative coordinates correctly rounded', () {
      expect(
        NearbyLocationService.roundToPrivacyGrid(-33.868812),
        -33.87,
      );
    });
  });
}
