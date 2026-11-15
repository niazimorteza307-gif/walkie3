import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import '../mesh.dart';
import '../settings.dart';
import '../store.dart';
import '../strings.dart';
import '../widgets.dart';
import 'map_screen.dart';

class ChannelScreen extends StatefulWidget {
  final Channel channel;
  const ChannelScreen({super.key, required this.channel});
  @override
  State<ChannelScreen> createState() => _ChannelScreenState();
}

class _ChannelScreenState extends State<ChannelScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _recorder = AudioRecorder();
  final _player = AudioPlayer();
  final _mesh = Mesh.i;
  String? _to; // null = everyone
  bool _recording = false;
  String? _playingId;
  int _lastCount = 0;
  bool _errShown = false;

  @override
  void initState() {
    super.initState();
    _mesh.addListener(_onMesh);
    _mesh.start(widget.channel);
  }

  @override
  void dispose() {
    _mesh.removeListener(_onMesh);
    _mesh.stop();
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  void _onMesh() {
    if (!mounted) return;
    final msgs = _mesh.messages;
    if (msgs.length > _lastCount) {
      // auto-play incoming voice, like a real radio
      for (final m in msgs.sublist(_lastCount)) {
        if (m.kind == 'voice' && m.from != settings.username && m.filePath != null &&
            DateTime.now().millisecondsSinceEpoch - m.ts < 15000) {
          _play(m);
        }
      }
      _toEnd();
    }
    _lastCount = msgs.length;
    if (_mesh.notice != null) {
      final n = _mesh.notice!;
      _mesh.notice = null;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr(n))));
    }
    if (_mesh.error != null && !_errShown) {
      _errShown = true;
      showError(context, AppError(_mesh.error!));
    }
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
        }
      });

  Future<void> _sendText() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    _text.clear();
    await _mesh.sendText(t, to: _to);
  }

  Future<void> _pickFile() async {
    final r = await FilePicker.platform.pickFiles();
    final p = r?.files.single.path;
    if (p == null) return;
    await _mesh.sendFile(p, to: _to, name: r!.files.single.name);
  }

  Future<void> _startTalk() async {
    if (!await _recorder.hasPermission()) return;
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
    setState(() => _recording = true);
  }

  Future<void> _stopTalk() async {
    if (!_recording) return;
    final path = await _recorder.stop();
    setState(() => _recording = false);
    if (path != null) await _mesh.sendFile(path, to: _to, kind: 'voice', name: 'voice.m4a');
  }

  Future<void> _play(Msg m) async {
    if (m.filePath == null) return;
    setState(() => _playingId = m.id);
    await _player.stop();
    await _player.play(DeviceFileSource(m.filePath!));
    _player.onPlayerComplete.first.then((_) {
      if (mounted) setState(() => _playingId = null);
    });
  }

  Widget _bubble(Msg m) {
    final cs = Theme.of(context).colorScheme;
    final mine = m.from == settings.username;
    Widget body;
    final path = m.filePath;
    if (m.kind == 'voice') {
      body = InkWell(
        onTap: () => _play(m),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(_playingId == m.id ? Icons.graphic_eq : Icons.play_circle_fill, size: 32),
          const SizedBox(width: 8),
          const Text('🎙'),
        ]),
      );
    } else if (path != null && (m.mime ?? '').startsWith('image/') && File(path).existsSync()) {
      body = InkWell(
        onTap: () => OpenFilex.open(path),
        child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.file(File(path), width: 220, fit: BoxFit.cover)),
      );
    } else if (path != null) {
      body = InkWell(
        onTap: () => OpenFilex.open(path),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.insert_drive_file),
          const SizedBox(width: 6),
          Flexible(child: Text(m.fileName ?? 'file', style: const TextStyle(decoration: TextDecoration.underline))),
        ]),
      );
    } else {
      body = Text(m.text);
    }
    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.all(10),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        decoration: BoxDecoration(
          color: mine ? cs.primaryContainer : cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(mine ? tr('me') : m.from,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: cs.primary)),
          if (m.to != null)
            Text('🔒 ${tr('private')} → ${m.to == settings.username ? tr('me') : m.to}',
                style: TextStyle(fontSize: 10, color: cs.tertiary)),
          const SizedBox(height: 2),
          body,
          Align(alignment: AlignmentDirectional.centerEnd, child: Text(hhmm(m.ts), style: const TextStyle(fontSize: 10))),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: _mesh,
      builder: (context, _) {
        final peers = _mesh.connected;
        final users = {..._mesh.knownUsers}..remove(settings.username);
        if (_to != null && !users.contains(_to)) _to = null;
        return Scaffold(
          appBar: AppBar(
            title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.channel.name),
              Text(
                (peers.isEmpty && _mesh.netUsers == 0)
                    ? tr('searching')
                    : '${peers.length} ${tr('nearby')} · ${_mesh.netUsers} ${tr('online')}',
                style: TextStyle(fontSize: 12, color: (peers.isEmpty && _mesh.netUsers == 0) ? cs.outline : cs.primary),
              ),
            ]),
            actions: [
              Tooltip(
                message: tr('encrypted'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(children: [
                    const Icon(Icons.lock, size: 16),
                    const SizedBox(width: 4),
                    Icon(_mesh.netOnline ? Icons.cloud_done : Icons.cloud_off, size: 20),
                  ]),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.radar),
                tooltip: tr('map'),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MapScreen(channel: widget.channel))),
              ),
            ],
            bottom: peers.isEmpty && _mesh.netUsers == 0 && _mesh.running
                ? const PreferredSize(preferredSize: Size.fromHeight(3), child: LinearProgressIndicator(minHeight: 3))
                : null,
          ),
          body: Column(children: [
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.all(12),
                itemCount: _mesh.messages.length,
                itemBuilder: (_, i) => _bubble(_mesh.messages[i]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                Text('${tr('to')}: '),
                DropdownButton<String?>(
                  value: _to,
                  underline: const SizedBox(),
                  items: [
                    DropdownMenuItem(value: null, child: Text(tr('to_all'))),
                    for (final u in users) DropdownMenuItem(value: u, child: Text(u)),
                  ],
                  onChanged: (v) => setState(() => _to = v),
                ),
              ]),
            ),
            GestureDetector(
              onLongPressStart: (_) => _startTalk(),
              onLongPressEnd: (_) => _stopTalk(),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                height: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(32),
                  color: _recording ? Colors.red : cs.primary,
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(_recording ? Icons.mic : Icons.mic_none, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(_recording ? tr('recording') : tr('hold_talk'),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: Row(children: [
                  IconButton(icon: const Icon(Icons.attach_file), tooltip: tr('send_file'), onPressed: _pickFile),
                  Expanded(
                    child: TextField(
                      controller: _text,
                      onSubmitted: (_) => _sendText(),
                      decoration: InputDecoration(hintText: tr('message'), isDense: true),
                    ),
                  ),
                  IconButton.filled(icon: const Icon(Icons.send), onPressed: _sendText),
                ]),
              ),
            ),
          ]),
        );
      },
    );
  }
}
