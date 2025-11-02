import 'dart:async';
import 'package:flutter/material.dart';
//import '../utils/prefs.dart';
import 'package:tutorat_core/utils/prefs.dart';

class Pomodoro extends StatefulWidget {
  final int minutes;
  const Pomodoro({super.key, this.minutes = 25});

  @override
  State<Pomodoro> createState() => _PomodoroState();
}

class _PomodoroState extends State<Pomodoro> {
  Timer? _timer;
  int _remaining = 0;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _remaining = widget.minutes * 60;
  }

  void _start() {
    if (_running) return;
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) async {
      if (_remaining <= 1) {
        t.cancel();
        setState(() { _running = false; _remaining = 0; });
        await Prefs.addStudyMinutes(widget.minutes);
        await Prefs.bumpStreakIfToday();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Session complète!')));
      } else {
        setState(() => _remaining--);
      }
    });
  }

  void _pause() {
    _timer?.cancel();
    setState(() => _running = false);
  }

  void _reset() {
    _timer?.cancel();
    setState(() { _running = false; _remaining = widget.minutes * 60; });
  }

  @override
  Widget build(BuildContext context) {
    final m = (_remaining ~/ 60).toString().padLeft(2,'0');
    final s = (_remaining % 60).toString().padLeft(2,'0');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text('Focus ${widget.minutes} min', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('$m:$s', style: Theme.of(context).textTheme.displaySmall),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton.icon(onPressed: _running ? null : _start, icon: const Icon(Icons.play_arrow), label: const Text('Start')),
                const SizedBox(width: 8),
                OutlinedButton.icon(onPressed: _running ? _pause : null, icon: const Icon(Icons.pause), label: const Text('Pause')),
                const SizedBox(width: 8),
                TextButton(onPressed: _reset, child: const Text('Reset')),
              ],
            )
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
