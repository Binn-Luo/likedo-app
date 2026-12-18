import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/l10n/app_strings.dart';
import 'tab_refresh_controller.dart';

class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _onDestinationSelected(int index) {
    final isReselected = index == navigationShell.currentIndex;
    // Keep an in-progress creation editor intact when Create is tapped again.
    navigationShell.goBranch(
      index,
      initialLocation: isReselected && index != 2,
    );

    // A second tap on the active destination refreshes its root page.
    if (isReselected) {
      TabRefreshController.refresh(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final labels = [s.home, s.shorts, s.create, s.messages, s.profile];
    final icons = [
      Icons.home_outlined,
      Icons.play_circle_outline,
      Icons.add_circle_outline,
      Icons.chat_bubble_outline,
      Icons.person_outline,
    ];
    final selected = [
      Icons.home,
      Icons.play_circle,
      Icons.add_circle,
      Icons.chat_bubble,
      Icons.person,
    ];

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: _onDestinationSelected,
        destinations: List.generate(
          5,
          (index) => NavigationDestination(
            icon: Icon(icons[index]),
            selectedIcon: Icon(selected[index]),
            label: labels[index],
          ),
        ),
      ),
    );
  }
}
