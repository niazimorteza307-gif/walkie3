import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:path_provider/path_provider.dart';

/// Disk cache for map tiles: every tile you view is saved automatically, and
/// [download] can pre-fetch a whole area so the map works with no internet.
class TileCache {
  static late Directory root;
  static const userAgent = 'com.example.walkie';
  static final _busy = <String>{};

  static Future<void> init() async {
    final b = await getApplicationSupportDirectory();
    root = Directory('${b.path}/tiles');
    await root.create(recursive: true);
  }

  static String urlFor(bool dark, int z, int x, int y) => dark
      ? 'https://${'abc'[(x + y) % 3]}.basemaps.cartocdn.com/dark_all/$z/$x/$y.png'
      : 'https://tile.openstreetmap.org/$z/$x/$y.png';

  static File fileFor(bool dark, int z, int x, int y) => File('${root.path}/${dark ? 'd' : 'l'}/$z/$x/$y.png');

  /// Downloads one tile into the cache. Returns true if it is cached afterwards.
  static Future<bool> fetch(bool dark, int z, int x, int y) async {
    final f = fileFor(dark, z, x, y);
    if (f.existsSync()) return true;
    if (!_busy.add(f.path)) return false;
    final c = HttpClient()..userAgent = userAgent;
    try {
      final req = await c.getUrl(Uri.parse(urlFor(dark, z, x, y))).timeout(const Duration(seconds: 15));
      final res = await req.close();
      if (res.statusCode != 200) {
        await res.drain();
        return false;
      }
      final bytes = await consolidateHttpClientResponseBytes(res);
      await f.parent.create(recursive: true);
      final part = File('${f.path}.part');
      await part.writeAsBytes(bytes);
      await part.rename(f.path);
      return true;
    } catch (_) {
      return false;
    } finally {
      c.close();
      _busy.remove(f.path);
    }
  }

  static int _tx(double lon, int z) => (((lon + 180) / 360) * (1 << z)).floor().clamp(0, (1 << z) - 1);
  static int _ty(double lat, int z) {
    final r = lat.clamp(-85.0, 85.0) * pi / 180;
    return (((1 - log(tan(r) + 1 / cos(r)) / pi) / 2) * (1 << z)).floor().clamp(0, (1 << z) - 1);
  }

  static List<List<int>> tilesFor(LatLngBounds b, int z0, int z1) {
    final out = <List<int>>[];
    for (var z = z0; z <= z1; z++) {
      final x0 = _tx(b.west, z), x1 = _tx(b.east, z);
      final y0 = _ty(b.north, z), y1 = _ty(b.south, z);
      for (var x = x0; x <= x1; x++) {
        for (var y = y0; y <= y1; y++) {
          out.add([z, x, y]);
        }
      }
    }
    return out;
  }

  static Future<void> clear() async {
    if (await root.exists()) await root.delete(recursive: true);
    await root.create(recursive: true);
  }
}

class CachedTileProvider extends TileProvider {
  final bool dark;
  CachedTileProvider(this.dark) : super(headers: const {'User-Agent': TileCache.userAgent});

  @override
  ImageProvider getImage(TileCoordinates c, TileLayer options) {
    final f = TileCache.fileFor(dark, c.z, c.x, c.y);
    if (f.existsSync()) return FileImage(f);
    TileCache.fetch(dark, c.z, c.x, c.y); // saves it for next time (offline)
    return NetworkImage(TileCache.urlFor(dark, c.z, c.x, c.y), headers: headers);
  }
}
