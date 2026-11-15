import 'dart:async';
import 'dart:typed_data';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'package:typed_data/typed_data.dart';

/// Internet transport without a server of your own: a public MQTT broker
/// (TLS) just forwards opaque, already-encrypted packets on a secret topic.
/// Change [host] to your own broker later if you want more control.
class NetLink {
  static const host = 'broker.hivemq.com';
  static const port = 8883;

  final String topic;
  final void Function(Uint8List) onData;
  final void Function() onChange;
  MqttServerClient? _c;
  Timer? _retry;
  bool online = false;
  bool _stopped = false;

  NetLink({required this.topic, required this.onData, required this.onChange});

  Future<void> start() async {
    _stopped = false;
    await _connect();
  }

  Future<void> _connect() async {
    if (_stopped) return;
    final id = 'walkie_${DateTime.now().microsecondsSinceEpoch}';
    final c = MqttServerClient.withPort(host, id, port);
    c.secure = true;
    c.keepAlivePeriod = 30;
    c.autoReconnect = true;
    c.logging(on: false);
    c.onConnected = () {
      online = true;
      onChange();
    };
    c.onAutoReconnected = () {
      online = true;
      onChange();
    };
    c.onDisconnected = () {
      online = false;
      onChange();
    };
    c.connectionMessage = MqttConnectMessage().withClientIdentifier(id).startClean();
    _c = c;
    try {
      await c.connect();
    } catch (_) {
      c.disconnect();
    }
    if (c.connectionStatus?.state != MqttConnectionState.connected) {
      online = false;
      onChange();
      if (!_stopped) _retry = Timer(const Duration(seconds: 15), _connect);
      return;
    }
    c.subscribe(topic, MqttQos.atLeastOnce);
    c.updates?.listen((events) {
      for (final e in events) {
        final m = e.payload;
        if (m is MqttPublishMessage) onData(Uint8List.fromList(m.payload.message));
      }
    });
  }

  bool publish(Uint8List data) {
    final c = _c;
    if (!online || c == null) return false;
    try {
      final buf = Uint8Buffer()..addAll(data);
      final b = MqttClientPayloadBuilder()..addBuffer(buf);
      c.publishMessage(topic, MqttQos.atLeastOnce, b.payload!);
      return true;
    } catch (_) {
      return false;
    }
  }

  void stop() {
    _stopped = true;
    _retry?.cancel();
    try {
      _c?.disconnect();
    } catch (_) {}
    online = false;
  }
}
