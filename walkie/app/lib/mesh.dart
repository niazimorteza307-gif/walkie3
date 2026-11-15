import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:nearby_connections/nearby_connections.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'internet.dart';
import 'secure.dart';
import 'settings.dart';
import 'store.dart';

const _serviceId = 'com.example.walkie.mesh';
const _strategy = Strategy.P2P_CLUSTER;
const _maxNetFile = 1000000; // bytes; larger files go only to nearby phones

class Peer {
  final String id, name;
  bool authed = false;
  Peer(this.id, this.name);
}

class LocPoint {
  final double lat, lng;
  final int ts;
  LocPoint(this.lat, this.lng, this.ts);
}

/// Hybrid radio. Two transports carry the same end-to-end encrypted packets:
///  1) Nearby Connections (Bluetooth / Wi-Fi Direct) - works with no internet,
///  2) a public MQTT broker over the internet - unlimited range.
/// A phone that has both bridges them, so offline phones are reachable from
/// far away through any neighbour that has internet.
class Mesh extends ChangeNotifier {
  static final Mesh i = Mesh._();
  Mesh._();

  Channel? channel;
  bool running = false;
  String? error; // 'perm' | 'start'
  String? notice; // one-shot hint for the UI
  final Map<String, Peer> peers = {};
  final List<Msg> messages = [];
  final Map<String, LocPoint> locations = {};
  final Set<String> knownUsers = {};

  SecretKey? _key;
  NetLink? _net;
  Timer? _timer;
  final Map<String, int> _onlineSeen = {};
  final Map<String, String> _tokens = {};
  final Map<String, String> _names = {};
  final Set<String> _requested = {};
  final Set<String> _seen = {};
  final Map<String, Future<void>> _chain = {};
  final Map<String, Payload> _filePayloads = {}; // "$endpoint:$pid"
  final Map<String, String> _filePaths = {}; // decrypted incoming files
  final Map<String, Msg> _pendingFileMsg = {};
  StreamSubscription<Position>? _gps;
  int _lastLocSent = 0;

  String get me => settings.username ?? '?';
  List<Peer> get connected => peers.values.where((p) => p.authed).toList();
  bool get netOnline => _net?.online ?? false;
  int get netUsers {
    final now = DateTime.now().millisecondsSinceEpoch;
    return _onlineSeen.entries.where((e) => e.key != me && now - e.value < 70000).length;
  }

  bool _mark(String id) {
    if (_seen.length > 4000) {
      _seen.removeAll(_seen.take(1000).toList());
    }
    return _seen.add(id);
  }

  // ------------------------------------------------------------------ lifecycle
  Future<void> start(Channel ch) async {
    await stop();
    channel = ch;
    error = null;
    running = true;
    messages
      ..clear()
      ..addAll(await Store.loadMessages(ch));
    for (final m in messages) {
      _seen.add(m.id);
      knownUsers.add(m.from);
    }
    notifyListeners();

    _key = await Secure.deriveKey(ch);
    if (!running) return; // left the screen while deriving

    // Internet link (secret topic derived from name + password)
    final topic = 'walkie/v1/${sha('topic:${ch.name}:${ch.password}').substring(0, 24)}';
    _net = NetLink(topic: topic, onData: _onNetData, onChange: _onNetChange)..start();

    // Nearby link
    if (!await _askPermissions()) {
      error = 'perm';
      notifyListeners();
    } else {
      final myName = '$me|${ch.tag}|${settings.deviceId}';
      try {
        await Nearby().startAdvertising(
          myName,
          _strategy,
          onConnectionInitiated: _onInit,
          onConnectionResult: _onResult,
          onDisconnected: _onDisc,
          serviceId: _serviceId,
        );
        await Nearby().startDiscovery(
          myName,
          _strategy,
          onEndpointFound: (id, name, sid) => _onFound(id, name, myName),
          onEndpointLost: (id) {
            if (id != null) _requested.remove(id);
          },
          serviceId: _serviceId,
        );
      } catch (_) {
        error = 'start';
        notifyListeners();
      }
    }
    _startGps();
    _timer = Timer.periodic(const Duration(seconds: 25), (_) {
      _presence();
      notifyListeners();
    });
  }

  Future<void> stop() async {
    running = false;
    _timer?.cancel();
    _timer = null;
    _gps?.cancel();
    _gps = null;
    _net?.stop();
    _net = null;
    try {
      await Nearby().stopAdvertising();
      await Nearby().stopDiscovery();
      await Nearby().stopAllEndpoints();
    } catch (_) {}
    peers.clear();
    _tokens.clear();
    _names.clear();
    _requested.clear();
    _filePayloads.clear();
    _filePaths.clear();
    _pendingFileMsg.clear();
    _onlineSeen.clear();
    _chain.clear();
    locations.clear();
    notifyListeners();
  }

  Future<bool> _askPermissions() async {
    final r = await [
      Permission.location,
      Permission.bluetoothScan,
      Permission.bluetoothAdvertise,
      Permission.bluetoothConnect,
      Permission.nearbyWifiDevices,
    ].request();
    // Old Android versions do not have the bluetooth/nearby permissions;
    // location is the one that must be granted everywhere.
    return r[Permission.location]?.isGranted ?? false;
  }

  // ------------------------------------------------------------------ packets
  /// plaintext = jsonLen(4) | json | optional file bytes  -> AES-GCM
  Future<Uint8List> _pack(Map<String, dynamic> j, [Uint8List? file]) async {
    final jb = utf8.encode(jsonEncode(j));
    final b = BytesBuilder()
      ..add((ByteData(4)..setUint32(0, jb.length)).buffer.asUint8List())
      ..add(jb);
    if (file != null) b.add(file);
    return Secure.encrypt(_key!, b.toBytes());
  }

  Future<(Map, Uint8List?)?> _unpack(List<int> data) async {
    final k = _key;
    if (k == null) return null;
    final plain = await Secure.decrypt(k, data);
    if (plain == null || plain.length < 4) return null; // wrong password / tampered
    try {
      final len = ByteData.sublistView(plain, 0, 4).getUint32(0);
      final j = jsonDecode(utf8.decode(plain.sublist(4, 4 + len))) as Map;
      final file = plain.length > 4 + len ? Uint8List.sublistView(plain, 4 + len) : null;
      return (j, file);
    } catch (_) {
      return null;
    }
  }

  void _queue(String id, Future<void> Function() f) {
    _chain[id] = (_chain[id] ?? Future.value()).then((_) => f()).catchError((_) {});
  }

  // ------------------------------------------------------------------ nearby: connecting
  void _onFound(String id, String name, String myName) {
    final p = name.split('|');
    if (p.length < 3 || p[1] != channel?.tag) return;
    if (peers.containsKey(id) || _requested.contains(id)) return;
    if (myName.compareTo(name) >= 0) return; // only one side starts the connection
    _requested.add(id);
    Nearby()
        .requestConnection(myName, id,
            onConnectionInitiated: _onInit, onConnectionResult: _onResult, onDisconnected: _onDisc)
        .catchError((_) {
      _requested.remove(id);
      return false;
    });
  }

  void _onInit(String id, ConnectionInfo info) {
    final p = info.endpointName.split('|');
    if (p.length < 3 || p[1] != channel?.tag) {
      Nearby().rejectConnection(id);
      return;
    }
    _tokens[id] = info.authenticationToken;
    _names[id] = p[0];
    Nearby().acceptConnection(id, onPayLoadRecieved: _onPayload, onPayloadTransferUpdate: _onTransfer);
  }

  void _onResult(String id, Status s) {
    if (s == Status.CONNECTED) {
      peers.putIfAbsent(id, () => Peer(id, _names[id] ?? '?'));
      // Encrypted hello bound to this connection's token: only someone with
      // the channel password can produce it.
      _send(id, {'t': 'hello', 'tok': _tokens[id]});
      // drop peers that never prove the password
      Future.delayed(const Duration(seconds: 12), () {
        final p = peers[id];
        if (p != null && !p.authed) {
          Nearby().disconnectFromEndpoint(id);
          peers.remove(id);
          notifyListeners();
        }
      });
      notifyListeners();
    } else {
      _requested.remove(id);
    }
  }

  void _onDisc(String id) {
    peers.remove(id);
    _tokens.remove(id);
    _names.remove(id);
    _requested.remove(id);
    notifyListeners();
  }

  // ------------------------------------------------------------------ nearby: receiving
  void _onPayload(String id, Payload p) {
    if (p.type == PayloadType.BYTES && p.bytes != null) {
      final data = p.bytes!;
      _queue(id, () async {
        final u = await _unpack(data);
        if (u == null) return;
        await _onJson(id, u.$1);
      });
    } else if (p.type == PayloadType.FILE) {
      _filePayloads['$id:${p.id}'] = p;
    }
  }

  void _onTransfer(String id, PayloadTransferUpdate u) {
    if (u.status == PayloadStatus.SUCCESS) _queue(id, () => _fileDone(id, u.id));
  }

  Future<void> _onJson(String id, Map j) async {
    if (j['t'] == 'hello') {
      if (j['tok'] != _tokens[id]) {
        Nearby().disconnectFromEndpoint(id);
        peers.remove(id);
        notifyListeners();
        return;
      }
      final peer = peers.putIfAbsent(id, () => Peer(id, _names[id] ?? '?'));
      peer.authed = true;
      knownUsers.add(peer.name);
      _broadcastLoc(only: id);
      notifyListeners();
      return;
    }
    final peer = peers[id];
    if (peer == null || !peer.authed) return;
    if (j['t'] == 'msg' && j['pid'] != null) {
      _pendingFileMsg['$id:${j['pid']}'] = Msg.fromWire(j);
      await _tryFinishFile(id, j['pid']);
    } else {
      await _handleData(id, j, null);
    }
  }

  /// Handles a decrypted packet from [src] (an endpoint id, or 'net').
  Future<void> _handleData(String src, Map j, Uint8List? fileBytes) async {
    final t = j['t'];
    if (t == 'msg') {
      final m = Msg.fromWire(j);
      if (m.fileName != null) {
        if (fileBytes == null) return;
        if (_seen.contains(m.id)) return;
        final dest = await _destPath(m);
        await File(dest).writeAsBytes(fileBytes);
        m.filePath = dest;
      }
      _accept(m, from: src);
    } else if (t == 'loc') {
      if (!_mark(j['id'])) return;
      locations[j['user']] = LocPoint((j['lat'] as num).toDouble(), (j['lng'] as num).toDouble(), j['ts']);
      knownUsers.add(j['user']);
      final ttl = (j['ttl'] ?? 0) as int;
      if (ttl > 1) {
        final f = Map<String, dynamic>.from(j)..['ttl'] = ttl - 1;
        for (final p in connected.where((p) => p.id != src)) {
          _send(p.id, f);
        }
      }
      if (src != 'net') _netPublishJson(Map<String, dynamic>.from(j));
      notifyListeners();
    } else if (t == 'pres') {
      if (!_mark(j['id'])) return;
      _onlineSeen[j['user']] = DateTime.now().millisecondsSinceEpoch;
      knownUsers.add(j['user']);
      notifyListeners();
    }
  }

  Future<void> _fileDone(String id, int pid) async {
    final key = '$id:$pid';
    final p = _filePayloads[key];
    if (p == null || _filePaths.containsKey(key) || peers[id]?.authed != true) return;
    final dir = await _filesDir();
    final raw = '${dir.path}/raw_${DateTime.now().microsecondsSinceEpoch}_$pid';
    try {
      if (p.uri != null && p.uri!.isNotEmpty) {
        await Nearby().copyFileAndDeleteOriginal(p.uri!, raw);
      } else if (p.filePath != null) {
        await File(p.filePath!).copy(raw);
      } else {
        return;
      }
      final plain = await _unpack(await File(raw).readAsBytes());
      await File(raw).delete();
      if (plain == null || plain.$2 == null) return; // wrong key / corrupted
      await File('$raw.dec').writeAsBytes(plain.$2!);
      _filePaths[key] = '$raw.dec';
    } catch (_) {
      return;
    }
    await _tryFinishFile(id, pid);
  }

  Future<void> _tryFinishFile(String id, int pid) async {
    final key = '$id:$pid';
    final m = _pendingFileMsg[key];
    final dec = _filePaths[key];
    if (m == null || dec == null) return;
    _pendingFileMsg.remove(key);
    _filePaths.remove(key);
    _filePayloads.remove(key);
    if (_seen.contains(m.id)) {
      try {
        await File(dec).delete();
      } catch (_) {}
      return;
    }
    final dest = await _destPath(m);
    try {
      await File(dec).rename(dest);
    } catch (_) {
      return;
    }
    m.filePath = dest;
    _accept(m, from: id);
  }

  Future<String> _destPath(Msg m) async {
    final dir = await _filesDir();
    final safe = (m.fileName ?? 'file').replaceAll(RegExp(r'[^\w\.\-]'), '_');
    return '${dir.path}/${m.id}_$safe';
  }

  Future<Directory> _filesDir() async {
    final base = await getApplicationDocumentsDirectory();
    final d = Directory('${base.path}/walkie_files');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  /// Show a new message and relay it on both transports.
  void _accept(Msg m, {String? from}) {
    if (!_mark(m.id)) return;
    knownUsers.add(m.from);
    if (m.to == null || m.to == me || m.from == me) {
      messages.add(m);
      Store.saveMessages(channel!, messages);
    }
    if (m.ttl > 1) {
      final f = m.forwarded();
      for (final p in connected.where((p) => p.id != from)) {
        _sendMsg(p.id, f);
      }
    }
    if (from != 'net') _netPublishMsg(m);
    notifyListeners();
  }

  // ------------------------------------------------------------------ nearby: sending
  Future<void> _send(String id, Map<String, dynamic> j) async {
    try {
      await Nearby().sendBytesPayload(id, await _pack(j));
    } catch (_) {}
  }

  Future<void> _sendMsg(String ep, Msg m) async {
    final j = m.toWire();
    if (m.filePath != null) {
      try {
        final bytes = await File(m.filePath!).readAsBytes();
        final enc = await _pack({'t': 'file'}, bytes);
        final tmp = await getTemporaryDirectory();
        final encPath = '${tmp.path}/enc_${DateTime.now().microsecondsSinceEpoch}';
        await File(encPath).writeAsBytes(enc);
        j['pid'] = await Nearby().sendFilePayload(ep, encPath);
      } catch (_) {
        return;
      }
    }
    await _send(ep, j);
  }

  Future<void> _originate(Msg m) async {
    _mark(m.id);
    messages.add(m);
    Store.saveMessages(channel!, messages);
    notifyListeners();
    _netPublishMsg(m);
    for (final p in connected) {
      await _sendMsg(p.id, m);
    }
  }

  Future<void> sendText(String text, {String? to}) => _originate(Msg.make(me, to, text, 'text'));

  Future<void> sendFile(String path, {String? to, String kind = 'file', String? name}) {
    final fname = name ?? path.split(Platform.pathSeparator).last;
    final ext = fname.split('.').last.toLowerCase();
    final mime = const {
          'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png', 'gif': 'image/gif', 'webp': 'image/webp',
          'm4a': 'audio/mp4', 'txt': 'text/plain', 'pdf': 'application/pdf',
        }[ext] ??
        'application/octet-stream';
    return _originate(Msg.make(me, to, '', kind, fileName: fname, mime: mime, filePath: path));
  }

  // ------------------------------------------------------------------ internet link
  void _onNetChange() {
    if (_net?.online == true) {
      _presence();
      _broadcastLoc(netOnly: true);
    }
    notifyListeners();
  }

  void _onNetData(Uint8List data) {
    _queue('net', () async {
      final u = await _unpack(data);
      if (u == null) return; // not our channel key, or tampered
      await _handleData('net', u.$1, u.$2);
    });
  }

  Future<void> _netPublishJson(Map<String, dynamic> j) async {
    final n = _net;
    if (n == null || !n.online || _key == null) return;
    n.publish(await _pack(j));
  }

  Future<void> _netPublishMsg(Msg m) async {
    final n = _net;
    if (n == null || !n.online || _key == null) return;
    Uint8List? file;
    if (m.filePath != null) {
      final f = File(m.filePath!);
      if (!await f.exists()) return;
      if (await f.length() > _maxNetFile) {
        if (m.from == me) {
          notice = 'net_file_too_big';
          notifyListeners();
        }
        return;
      }
      file = await f.readAsBytes();
    }
    n.publish(await _pack(m.toWire(), file));
  }

  void _presence() {
    final id = 'pr${DateTime.now().microsecondsSinceEpoch}${settings.deviceId}';
    _mark(id);
    _netPublishJson({'t': 'pres', 'id': id, 'user': me});
  }

  // ------------------------------------------------------------------ GPS
  Future<void> _startGps() async {
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return;
    _gps = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 3),
    ).listen((p) {
      locations[me] = LocPoint(p.latitude, p.longitude, DateTime.now().millisecondsSinceEpoch);
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - _lastLocSent > 8000) {
        _lastLocSent = now;
        _broadcastLoc();
      }
      notifyListeners();
    });
  }

  void _broadcastLoc({String? only, bool netOnly = false}) {
    final l = locations[me];
    if (l == null) return;
    final id = 'loc${DateTime.now().microsecondsSinceEpoch}${settings.deviceId}';
    _mark(id);
    final j = <String, dynamic>{'t': 'loc', 'id': id, 'user': me, 'lat': l.lat, 'lng': l.lng, 'ts': l.ts, 'ttl': 4};
    if (only != null) {
      _send(only, j);
      return;
    }
    if (!netOnly) {
      for (final p in connected) {
        _send(p.id, j);
      }
    }
    _netPublishJson(j);
  }
}
