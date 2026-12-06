import 'dart:async';

import 'package:flutter/material.dart';
import 'dashboard/expenses_list_screen.dart';
import 'insights/insights_screen.dart';
import 'profile/profile_screen.dart';
import '../core/theme/app_design.dart';
import '../core/theme/app_text_styles.dart';
import '../widgets/app_update_dialog.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _selectedIndex = 0;
  late PageController _pageController;
  Timer? _updateCheckTimer;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _selectedIndex);

    // Look for a newer GitHub release shortly after the app opens (once per
    // launch, never during a share; see AppUpdateFlow.checkOnLaunch).
    _updateCheckTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) AppUpdateFlow.checkOnLaunch(context);
    });
  }

  @override
  void dispose() {
    _updateCheckTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PageView(
        controller: _pageController,
        onPageChanged: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        children: const [
          ExpensesScreen(),
          InsightsScreen(),
          ProfileScreen(),
        ],
      ),
      // Material 3 navigation bar: pill indicator behind the selected icon.
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: AppDesign.borderOf(context))),
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: _onItemTapped,
          backgroundColor: AppDesign.surfaceElevatedOf(context),
          surfaceTintColor: Colors.transparent,
          height: 64, // slimmer than the 80 dp default
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => AppTextStyles.bodySmallOf(context).copyWith(
              fontSize: 12,
              fontWeight: states.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.luggage_outlined),
              selectedIcon: Icon(Icons.luggage),
              label: 'Trips',
            ),
            NavigationDestination(
              icon: Icon(Icons.insights_outlined),
              selectedIcon: Icon(Icons.insights),
              label: 'Insights',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
