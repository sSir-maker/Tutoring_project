import 'package:flutter/material.dart';
import 'student_home_screen.dart';
import 'student_resources_screen.dart';
import 'student_careers_screen.dart';
import 'student_account_screen.dart';
import 'student_search_screen.dart';


class StudentRoot extends StatefulWidget {
  const StudentRoot({super.key});
  @override
  State<StudentRoot> createState() => _StudentRootState();
}

class _StudentRootState extends State<StudentRoot> {
  int _index = 0;
  final _pages = const [
    StudentHomeScreen(),       // Accueil
    StudentResourcesScreen(),  // Ressources
    StudentSearchScreen(),     // Recherche
    StudentCareersScreen(),    // Carrières
    StudentAccountScreen(),    // Compte
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _pages[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Accueil'),
          NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: 'Ressources'),
          NavigationDestination(icon: Icon(Icons.search_outlined), selectedIcon: Icon(Icons.search), label: 'Recherche'),
          NavigationDestination(icon: Icon(Icons.work_outline), selectedIcon: Icon(Icons.work), label: 'Carrières'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Compte'),
        ],
      ),
    );
  }
}
