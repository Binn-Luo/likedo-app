import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/app/tab_refresh_controller.dart';

void main() {
  group('TabRefreshController', () {
    test('increments the refresh version for the selected tab', () {
      final refresh = TabRefreshController.listenable(0);
      final before = refresh.value;

      TabRefreshController.refresh(0);

      expect(refresh.value, before + 1);
    });

    test('does not refresh other tabs', () {
      final home = TabRefreshController.listenable(0);
      final profile = TabRefreshController.listenable(4);
      final homeBefore = home.value;
      final profileBefore = profile.value;

      TabRefreshController.refresh(0);

      expect(home.value, homeBefore + 1);
      expect(profile.value, profileBefore);
    });
  });
}
