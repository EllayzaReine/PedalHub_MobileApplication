import 'package:flutter/material.dart';
import '../../config/app_theme.dart';
import 'home_tab.dart';
import 'notifications_tab.dart';
import 'borrowing_tab.dart';
import 'report_tab.dart';
import 'profile_tab.dart';

class MainNavigation extends StatefulWidget {
  final int initialIndex; // ✅ Add this parameter

  const MainNavigation({Key? key, this.initialIndex = 0})
    : super(key: key); // ✅ Add default value

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex; // ✅ Initialize with the passed index
  }

  void _navigateToTab(int index) {
    setState(() {
      _currentIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> _screens = [
      HomeTab(onNavigateToTab: _navigateToTab),
      NotificationsTab(),
      BorrowingTab(),
      ReportTab(),
      ProfileTab(),
    ];

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (!didPop) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Go to Profile tab to logout'),
              backgroundColor: AppTheme.greenLightColor,
              duration: Duration(seconds: 2),
            ),
          );
        }
      },
      child: Scaffold(
        body: IndexedStack(index: _currentIndex, children: _screens),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            boxShadow: [
              BoxShadow(
                color: AppTheme.darkColor.withOpacity(0.1),
                blurRadius: 10,
                offset: Offset(0, -5),
              ),
            ],
          ),
          child: BottomNavigationBar(
            currentIndex: _currentIndex,
            onTap: (index) {
              setState(() => _currentIndex = index);
            },
            type: BottomNavigationBarType.fixed,
            backgroundColor: AppTheme.whiteColor,
            selectedItemColor: AppTheme.redColor,
            unselectedItemColor: AppTheme.greenLightColor,
            selectedLabelStyle: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
            unselectedLabelStyle: TextStyle(fontSize: 12),
            items: [
              BottomNavigationBarItem(
                icon: Icon(Icons.home_outlined),
                activeIcon: Icon(Icons.home, size: 28),
                label: 'Home',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.notifications_outlined),
                activeIcon: Icon(Icons.notifications, size: 28),
                label: 'Notifications',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.pedal_bike_outlined),
                activeIcon: Icon(Icons.pedal_bike, size: 28),
                label: 'Borrow',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.report_outlined),
                activeIcon: Icon(Icons.report, size: 28),
                label: 'Report',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.person_outline),
                activeIcon: Icon(Icons.person, size: 28),
                label: 'Profile',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
