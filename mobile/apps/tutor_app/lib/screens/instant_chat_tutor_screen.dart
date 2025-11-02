import 'package:flutter/material.dart';
import 'package:tutorat_core/services/realtime_service.dart';

class InstantChatTutorScreen extends StatefulWidget {
  final String helpRequestId;
  const InstantChatTutorScreen({super.key, required this.helpRequestId});

  @override
  State<InstantChatTutorScreen> createState() => _InstantChatTutorScreenState();
}

class _InstantChatTutorScreenState extends State<InstantChatTutorScreen> {
  final _rt = RealtimeService();
  final _ctl = TextEditingController();
  final _msgs = <String>[];

  @override
  void initState() {
    super.initState();
    _rt.connectInstantHelp(
      helpRequestId: widget.helpRequestId,
      onEvent: (evt) {
        setState(() {
          _msgs.add(evt.toString());
        });
      },
    ).then((_) {
      // annonce "tutor_joined"
      _rt.send({"type":"tutor_joined"});
    });
  }

  @override
  void dispose() {
    _rt.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Instant Chat — #${widget.helpRequestId}')),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(8),
              itemCount: _msgs.length,
              itemBuilder: (_, i) => Text(_msgs[i]),
            ),
          ),
          Row(
            children: [
              Expanded(child: TextField(controller: _ctl, decoration: const InputDecoration(hintText: 'Message'))),
              IconButton(
                icon: const Icon(Icons.send),
                onPressed: () {
                  final t = _ctl.text.trim();
                  if (t.isEmpty) return;
                  _ctl.clear();
                  _rt.send({"type":"chat_message","text":t});
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
