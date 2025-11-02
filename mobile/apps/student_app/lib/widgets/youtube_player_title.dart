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
  late final YoutubePlayerController _controller;

  @override
  void initState() {
    super.initState();
    // Option A: controller prêt à l’emploi pour une vidéo unique
    _controller = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: false, // <-- c’est ici maintenant, pas dans Params
      params: const YoutubePlayerParams(
        showFullscreenButton: true,
        // autres options utiles:
        // showControls: true,
        // mute: false,
        // enableCaption: true,
        // captionLanguage: 'en',
      ),
    );

    // Option B (alternative si tu préfères l’autre pattern) :
    // _controller = YoutubePlayerController(
    //   params: const YoutubePlayerParams(showFullscreenButton: true),
    // )..cueVideoById(videoId: widget.videoId); // cue = pas d’autoplay
  }

  @override
  void dispose() {
    _controller.close();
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
              child: YoutubePlayer(controller: _controller),
            ),
          ],
        ),
      ),
    );
  }
}
