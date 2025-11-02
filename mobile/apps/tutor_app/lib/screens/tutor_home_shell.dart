import 'package:flutter/material.dart';
import 'availability_screen.dart';
import 'tutor_bookings_screen.dart';
import 'tutor_request_screen.dart';
import 'tutor_profile_screen.dart';
import 'tutor_dashboard_screen.dart';
import 'account_screen.dart';

class TutorHomeShell extends StatefulWidget {
  const TutorHomeShell({super.key});

  @override
  State<TutorHomeShell> createState() => _TutorHomeShellState();
}

class _TutorHomeShellState extends State<TutorHomeShell> {
  int _idx = 0;

  final _tabs = const [
    _TabItem(label: 'Accueil', icon: Icons.home),
    _TabItem(label: 'Dispos', icon: Icons.schedule),
    _TabItem(label: 'Demandes', icon: Icons.inbox),
    _TabItem(label: 'Réservations', icon: Icons.event),
    _TabItem(label: 'Compte', icon: Icons.person),
  ];

  @override
  Widget build(BuildContext context) {
    final screens = [
      //const _HomeScreen(),
      const TutorDashboardScreen(),
      const AvailabilityScreen(),
      const TutorRequestsScreen(),
      const TutorBookingsScreen(),
      const TutorProfileScreen(),
      AccountScreen(),
    ];

    return Scaffold(
      // body: IndexedStack(index: _idx, children: screens),
      // bottomNavigationBar: NavigationBar(
      //   selectedIndex: _idx,
      //   onDestinationSelected: (i)=>setState(()=>_idx=i),
      //   destinations: _tabs.map((t)=>NavigationDestination(icon: Icon(t.icon), label: t.label)).toList(),
      body: screens[_idx],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _idx,
        onTap: (i)=>setState(()=>_idx=i),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_outlined), label: 'Accueil'),
          BottomNavigationBarItem(icon: Icon(Icons.inbox_outlined), label: 'Demandes'),
          BottomNavigationBarItem(icon: Icon(Icons.calendar_month_outlined), label: 'Dispos'),
          BottomNavigationBarItem(icon: Icon(Icons.event_available_outlined), label: 'Réservations'),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Compte'),
        ],
        type: BottomNavigationBarType.fixed,
    ));
  }
}

class _TabItem {
  final String label; final IconData icon;
  const _TabItem({required this.label, required this.icon});
}

// class _HomeScreen extends StatelessWidget {
//   const _HomeScreen({super.key});
//   @override
//   Widget build(BuildContext context) {
//     return const Scaffold(
//       body: Center(child: Text('Tableau de bord tuteur (statuts, récap rapide)')),
//     );
//   }
// }
