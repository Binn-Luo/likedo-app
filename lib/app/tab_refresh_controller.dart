import 'package:flutter/foundation.dart';

/// Broadcasts a refresh request when the active bottom-navigation tab is tapped again.
class TabRefreshController {
  TabRefreshController._();

  static final List<ValueNotifier<int>> _versions =
      List<ValueNotifier<int>>.generate(5, (_) => ValueNotifier<int>(0));

  static ValueListenable<int> listenable(int tabIndex) => _versions[tabIndex];

  static void refresh(int tabIndex) {
    final notifier = _versions[tabIndex];
    notifier.value++;
  }
}
