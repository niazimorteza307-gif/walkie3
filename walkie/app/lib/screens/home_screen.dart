import 'package:flutter/material.dart';
import '../store.dart';
import '../strings.dart';
import '../widgets.dart';
import 'channel_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Channel> _channels = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await Store.channels();
    if (mounted) {
      setState(() {
        _channels = c;
        _loading = false;
      });
    }
  }

  Future<void> _addDialog() async {
    final name = TextEditingController();
    final pass = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('add_channel')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('channel_hint'), style: Theme.of(ctx).textTheme.bodySmall),
          const SizedBox(height: 12),
          TextField(controller: name, decoration: InputDecoration(labelText: tr('channel_name'))),
          const SizedBox(height: 12),
          TextField(controller: pass, obscureText: true, decoration: InputDecoration(labelText: tr('channel_password'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(90, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('add')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final n = name.text.trim();
    if (n.isEmpty || pass.text.isEmpty) return;
    try {
      final ch = Channel(n, pass.text);
      await Store.addChannel(ch);
      await _load();
      if (mounted) _open(ch);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _open(Channel ch) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => ChannelScreen(channel: ch))).then((_) => _load());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('channels')),
        actions: [IconButton(icon: const Icon(Icons.settings), onPressed: () => showSettingsSheet(context))],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        children: [
          const DateBadge(),
          const SizedBox(height: 16),
          if (_loading)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (_channels.isEmpty)
            Padding(padding: const EdgeInsets.all(40), child: Center(child: Text(tr('no_channels')))),
          for (final c in _channels)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                leading: CircleAvatar(child: Text(c.name.characters.first.toUpperCase())),
                title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: tr('delete'),
                  onPressed: () async {
                    await Store.removeChannel(c);
                    _load();
                  },
                ),
                onTap: () => _open(c),
              ),
            ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addDialog,
        icon: const Icon(Icons.add),
        label: Text(tr('add_channel')),
      ),
    );
  }
}
