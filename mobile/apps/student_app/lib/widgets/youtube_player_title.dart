import 'package:flutter/material.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

class YoutubePlayerTile extends StatefulWidget {
  final String videoId; // ex: 'dQw4w9WgXcQ'
  final String title;

  const YoutubePlayerTile({
    super.key,
    required this.videoId,
    required this.title,
  });

  @override
  State<YoutubePlayerTile> createState() => _YoutubePlayerTileState();
}

class _YoutubePlayerTileState extends State<YoutubePlayerTile> {
  YoutubePlayerController? _controller;
  bool _isPlaying = false;

  void _startPlayer() {
    if (_controller != null) return;
    
    _controller = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: true, // Démarre automatiquement quand l'utilisateur clique
      params: const YoutubePlayerParams(
        showFullscreenButton: true,
      ),
    );
    setState(() => _isPlaying = true);
  }

  @override
  void dispose() {
    _controller?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            AspectRatio(
              aspectRatio: 16 / 9,
              child: _isPlaying && _controller != null
                  ? YoutubePlayer(controller: _controller!)
                  : _buildThumbnail(),
            ),
          ],
        ),
      ),
    );
  }

  /// Affiche une miniature YouTube cliquable au lieu de charger le lecteur directement
  Widget _buildThumbnail() {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Miniature YouTube
        Image.network(
          'https://img.youtube.com/vi/${widget.videoId}/hqdefault.jpg',
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            color: Colors.grey[300],
            child: const Icon(Icons.video_library, size: 48),
          ),
        ),
        // Overlay semi-transparent
        Container(color: Colors.black26),
        // Bouton Play
        Center(
          child: Material(
            color: Colors.red,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _startPlayer,
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Icon(Icons.play_arrow, color: Colors.white, size: 48),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
