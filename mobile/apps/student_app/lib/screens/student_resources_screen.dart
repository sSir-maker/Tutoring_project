import 'package:flutter/material.dart';
import 'package:student_app/widgets/youtube_player_title.dart';
//import '../utils/prefs.dart';
//import 'package:tutorat_core/tutorat_core.dart';
//import '../widgets/youtube_player_tile.dart';
import 'package:tutorat_core/utils/prefs.dart';

class StudentResourcesScreen extends StatelessWidget {
  const StudentResourcesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Exemple d’IDs vidéo (à remplacer par tes tutos)
    final videos = const [
      ('Intro à la POO', 'ViGQH5S1aLE'),
      ('Complexité — Notations O()', 'gxAaO2rsdIs'),
      ('SQL — Jointures', '9Pzj7Aj25lw'),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Ressources')),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: videos.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) {
          final (title, id) = (videos[i].$1, videos[i].$2);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YoutubePlayerTile(videoId: id, title: title),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () async {
                    await Prefs.saveLastResource(title);
                    // ignore: use_build_context_synchronously
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ajouté au “Reprendre”')));
                  },
                  child: const Text('Marquer comme visionné'),
                ),
              )
            ],
          );
        },
      ),
    );
  }
}
