import 'dart:typed_data';

export 'area_store_io.dart' if (dart.library.js_interop) 'area_store_web.dart';

/// Where the terrain areas are kept on the device (lib/terrain/dem_loader.dart), by path such as
/// `areas/borjomi/1/dem.u16`. An area's version never changes, so a kept file never goes out of date. On the web the
/// service worker (web/sw.js) does this instead.
abstract class AreaStore {
  /// The kept file, or null.
  Future<Uint8List?> read(String path);
  Future<bool> exists(String path);
  Future<void> write(String path, Uint8List bytes);
  Future<void> delete(String path);

  /// Removes every kept version of area [id] but [version].
  Future<void> keepOnly(String id, int version);
}
