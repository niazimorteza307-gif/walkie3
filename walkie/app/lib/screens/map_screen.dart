import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../mesh.dart';
import '../settings.dart';
import '../store.dart';
import '../strings.dart';
import '../tilecache.dart';

/// Members' positions. "Radar" needs nothing but GPS. "Map" uses a disk tile
/// cache: tiles you view are saved, and you can download a whole area for offline use.
class MapScreen extends StatefulWidget {
  final Channel channel;
  const MapScreen({super.key, required this.channel});
  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  bool _radar = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${tr('map')} - ${widget.channel.name}'),
        actions: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: true, label: Text(tr('radar'))),
              ButtonSegment(value: false, label: Text(tr('map_view'))),
            ],
            selected: {_radar},
            onSelectionChanged: (s) => setState(() => _radar = s.first),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListenableBuilder(
        listenable: Mesh.i,
        builder: (context, _) => _radar ? _RadarView(locs: Mesh.i.locations) : _TileMapView(locs: Mesh.i.locations),
      ),
    );
  }
}

// ---------------------------------------------------------------- radar (no tiles needed)
class _RadarView extends StatelessWidget {
  final Map<String, LocPoint> locs;
  const _RadarView({required this.locs});

  @override
  Widget build(BuildContext context) {
    final mine = locs[settings.username];
    if (mine == null) return Center(child: Text(tr('no_gps')));
    final others = <String, _Rel>{};
    locs.forEach((u, l) {
      if (u == settings.username) return;
      final d = Geolocator.distanceBetween(mine.lat, mine.lng, l.lat, l.lng);
      final b = Geolocator.bearingBetween(mine.lat, mine.lng, l.lat, l.lng) * pi / 180;
      others[u] = _Rel(d, b);
    });
    return CustomPaint(
      size: Size.infinite,
      painter: _RadarPainter(others, Theme.of(context).colorScheme, tr('north')),
    );
  }
}

class _Rel {
  final double dist, bearing;
  _Rel(this.dist, this.bearing);
}

class _RadarPainter extends CustomPainter {
  final Map<String, _Rel> others;
  final ColorScheme cs;
  final String north;
  _RadarPainter(this.others, this.cs, this.north);

  static String _fmt(double m) => m < 1000 ? '${m.round()} m' : '${(m / 1000).toStringAsFixed(1)} km';

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final radius = min(size.width, size.height) / 2 - 36;
    final maxD = others.values.fold<double>(0, (a, r) => max(a, r.dist));
    const steps = [50.0, 100.0, 250.0, 500.0, 1000.0, 2500.0, 5000.0, 10000.0, 25000.0, 50000.0, 100000.0, 500000.0, 2000000.0, 20000000.0];
    final scale = steps.firstWhere((s) => s >= maxD * 1.1, orElse: () => steps.last);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..color = cs.outlineVariant
      ..strokeWidth = 1;
    for (var i = 1; i <= 4; i++) {
      canvas.drawCircle(c, radius * i / 4, ring);
    }
    canvas.drawLine(Offset(c.dx - radius, c.dy), Offset(c.dx + radius, c.dy), ring);
    canvas.drawLine(Offset(c.dx, c.dy - radius), Offset(c.dx, c.dy + radius), ring);
    _text(canvas, north, Offset(c.dx - 6, c.dy - radius - 20), cs.primary, 14, bold: true);
    _text(canvas, _fmt(scale), Offset(c.dx + 4, c.dy - radius + 2), cs.outline, 10);

    canvas.drawCircle(c, 9, Paint()..color = cs.primary);
    others.forEach((name, r) {
      final f = (r.dist / scale).clamp(0.0, 1.0) * radius;
      final p = Offset(c.dx + f * sin(r.bearing), c.dy - f * cos(r.bearing));
      canvas.drawCircle(p, 8, Paint()..color = Colors.redAccent);
      _text(canvas, '$name\n${_fmt(r.dist)}', p + const Offset(12, -12), cs.onSurface, 12);
    });
  }

  void _text(Canvas canvas, String t, Offset o, Color color, double size, {bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(color: color, fontSize: size, fontWeight: bold ? FontWeight.bold : null)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, o);
  }

  @override
  bool shouldRepaint(covariant _RadarPainter old) => true;
}

// ---------------------------------------------------------------- tile map with offline cache
class _TileMapView extends StatefulWidget {
  final Map<String, LocPoint> locs;
  const _TileMapView({required this.locs});
  @override
  State<_TileMapView> createState() => _TileMapViewState();
}

class _TileMapViewState extends State<_TileMapView> {
  final _map = MapController();
  static const _maxTiles = 1500;

  Future<void> _download(bool dark) async {
    final cam = _map.camera;
    final z0 = cam.zoom.floor().clamp(3, 17);
    var z1 = min(z0 + 3, 17);
    var tiles = TileCache.tilesFor(cam.visibleBounds, z0, z1);
    while (tiles.length > _maxTiles && z1 > z0) {
      z1--;
      tiles = TileCache.tilesFor(cam.visibleBounds, z0, z1);
    }
    if (tiles.length > _maxTiles) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('area_too_big'))));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('download_area')),
        content: Text('${tiles.length} ${tr('tiles')} (zoom $z0-$z1)\n${tr('tile_policy')}'),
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
    if (ok != true || !mounted) return;

    final done = ValueNotifier<int>(0);
    var cancel = false;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(tr('downloading')),
        content: ValueListenableBuilder<int>(
          valueListenable: done,
          builder: (_, v, __) => Column(mainAxisSize: MainAxisSize.min, children: [
            LinearProgressIndicator(value: v / tiles.length),
            const SizedBox(height: 8),
            Text('$v / ${tiles.length}'),
          ]),
        ),
        actions: [
          TextButton(
            onPressed: () {
              cancel = true;
              Navigator.pop(ctx);
            },
            child: Text(tr('cancel')),
          ),
        ],
      ),
    );

    var next = 0;
    Future<void> worker() async {
      while (!cancel) {
        final k = next++;
        if (k >= tiles.length) return;
        final t = tiles[k];
        await TileCache.fetch(dark, t[0], t[1], t[2]);
        done.value++;
      }
    }

    await Future.wait(List.generate(4, (_) => worker()));
    if (mounted && !cancel) {
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('download_done'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final pts = {for (final e in widget.locs.entries) e.key: LatLng(e.value.lat, e.value.lng)};
    return Stack(children: [
      FlutterMap(
        mapController: _map,
        options: MapOptions(
          initialCenter: pts[settings.username] ?? (pts.values.isNotEmpty ? pts.values.first : const LatLng(35.6892, 51.3890)),
          initialZoom: 15,
        ),
        children: [
          TileLayer(
            urlTemplate: TileCache.urlFor(dark, 0, 0, 0).replaceAll('/0/0/0', '/{z}/{x}/{y}'),
            tileProvider: CachedTileProvider(dark),
            userAgentPackageName: TileCache.userAgent,
          ),
          MarkerLayer(markers: [
            for (final e in pts.entries)
              Marker(
                point: e.value,
                width: 90,
                height: 64,
                child: Column(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(8)),
                    child: Text(e.key == settings.username ? tr('me') : e.key, style: const TextStyle(fontSize: 11)),
                  ),
                  Icon(Icons.location_pin, size: 34, color: e.key == settings.username ? cs.primary : Colors.redAccent),
                ]),
              ),
          ]),
        ],
      ),
      Positioned(
        right: 16,
        bottom: 16,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          FloatingActionButton.small(
            heroTag: 'dl',
            tooltip: tr('download_area'),
            onPressed: () => _download(dark),
            child: const Icon(Icons.download_for_offline),
          ),
          const SizedBox(height: 10),
          FloatingActionButton(
            heroTag: 'me',
            onPressed: () {
              final me = pts[settings.username];
              if (me != null) _map.move(me, 16);
            },
            child: const Icon(Icons.my_location),
          ),
        ]),
      ),
    ]);
  }
}
