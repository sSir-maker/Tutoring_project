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

  // Chargement paresseux - la page est créée seulement quand on y accède
  Widget _buildCurrentPage() {
    switch (_index) {
      case 0:
        return const StudentHomeScreen();
      case 1:
        return const StudentResourcesScreen();
      case 2:
        return const StudentSearchScreen();
      case 3:
        return const StudentCareersScreen();
      case 4:
        return const StudentAccountScreen();
      default:
        return const StudentHomeScreen();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _buildCurrentPage(),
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
