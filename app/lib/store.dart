import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'settings.dart';

String sha(String s) => sha256.convert(utf8.encode(s)).toString();

class AppError implements Exception {
  final String code;
  AppError(this.code);
  @override
  String toString() => code;
}

/// Accounts live only on this phone (salted hash, no server).
class Accounts {
  static Future<Map<String, dynamic>> _all() async {
    final p = await SharedPreferences.getInstance();
    return Map<String, dynamic>.from(jsonDecode(p.getString('accounts') ?? '{}'));
  }

  static Future<void> register(String u, String pass) async {
    if (u.length < 3 || pass.length < 4) throw AppError('invalid_input');
    final all = await _all();
    if (all.containsKey(u)) throw AppError('user_exists');
    final salt = Random.secure().nextInt(1 << 32).toRadixString(16);
    all[u] = {'salt': salt, 'hash': sha('$salt:$pass')};
    final p = await SharedPreferences.getInstance();
    await p.setString('accounts', jsonEncode(all));
    settings.setSession(u);
  }

  static Future<void> login(String u, String pass) async {
    final a = (await _all())[u];
    if (a == null || a['hash'] != sha('${a['salt']}:$pass')) throw AppError('bad_credentials');
    settings.setSession(u);
  }
}

/// A channel = a name + a password. Phones that enter the same pair find each other.
class Channel {
  final String name, password;
  Channel(this.name, this.password);
  String get tag => sha('chan:$name').substring(0, 8);
  Map toJson() => {'name': name, 'password': password};
  factory Channel.fromJson(Map j) => Channel(j['name'], j['password']);
}

class Msg {
  final String id, from, text, kind; // kind: text | file | voice
  final String? to, fileName, mime;
  final int ts;
  int ttl;
  String? filePath; // local path of the file/voice clip
  Msg({
    required this.id,
    required this.from,
    this.to,
    this.text = '',
    this.kind = 'text',
    required this.ts,
    this.ttl = 5,
    this.fileName,
    this.mime,
    this.filePath,
  });

  factory Msg.make(String from, String? to, String text, String kind, {String? fileName, String? mime, String? filePath}) => Msg(
        id: '${DateTime.now().microsecondsSinceEpoch}${settings.deviceId}',
        from: from,
        to: to,
        text: text,
        kind: kind,
        ts: DateTime.now().millisecondsSinceEpoch,
        fileName: fileName,
        mime: mime,
        filePath: filePath,
      );

  Map<String, dynamic> toWire() => {
        't': 'msg',
        'id': id,
        'from': from,
        'to': to,
        'text': text,
        'kind': kind,
        'ts': ts,
        'ttl': ttl,
        if (fileName != null) 'file': {'name': fileName, 'mime': mime},
      };

  factory Msg.fromWire(Map j) => Msg(
        id: j['id'],
        from: j['from'],
        to: j['to'],
        text: j['text'] ?? '',
        kind: j['kind'] ?? 'text',
        ts: j['ts'],
        ttl: j['ttl'] ?? 0,
        fileName: j['file']?['name'],
        mime: j['file']?['mime'],
      );

  Msg forwarded() => Msg(
      id: id, from: from, to: to, text: text, kind: kind, ts: ts, ttl: ttl - 1,
      fileName: fileName, mime: mime, filePath: filePath);

  Map<String, dynamic> toStore() => {...toWire(), 'path': filePath};
  factory Msg.fromStore(Map j) => Msg.fromWire(j)..filePath = j['path'];
}

class Store {
  static String _chKey() => 'channels_${settings.username}';
  static String _msgKey(Channel c) => 'msgs_${settings.username}_${c.tag}';

  static Future<List<Channel>> channels() async {
    final p = await SharedPreferences.getInstance();
    final l = jsonDecode(p.getString(_chKey()) ?? '[]') as List;
    return l.map((e) => Channel.fromJson(e)).toList();
  }

  static Future<void> addChannel(Channel c) async {
    final list = await channels();
    if (list.any((e) => e.name == c.name)) throw AppError('channel_exists');
    list.add(c);
    final p = await SharedPreferences.getInstance();
    await p.setString(_chKey(), jsonEncode(list.map((e) => e.toJson()).toList()));
  }

  static Future<void> removeChannel(Channel c) async {
    final list = (await channels())..removeWhere((e) => e.name == c.name);
    final p = await SharedPreferences.getInstance();
    await p.setString(_chKey(), jsonEncode(list.map((e) => e.toJson()).toList()));
    await p.remove(_msgKey(c));
  }

  static Future<List<Msg>> loadMessages(Channel c) async {
    final p = await SharedPreferences.getInstance();
    final l = jsonDecode(p.getString(_msgKey(c)) ?? '[]') as List;
    return l.map((e) => Msg.fromStore(e)).toList();
  }

  static Future<void> saveMessages(Channel c, List<Msg> msgs) async {
    final p = await SharedPreferences.getInstance();
    final tail = msgs.length > 200 ? msgs.sublist(msgs.length - 200) : msgs;
    await p.setString(_msgKey(c), jsonEncode(tail.map((m) => m.toStore()).toList()));
  }
}
