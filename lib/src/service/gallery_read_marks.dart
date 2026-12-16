import 'package:drift/drift.dart';
import '../database/database.dart';
import '../enum/config_enum.dart';
import 'local_config_service.dart';

/// Independent of details history and resume position, including page one.
class GalleryReadMarks {
  static const key = ConfigEnum.galleryReadMark;

  static Stream<Set<int>> watchAll() {
    final t = appDb.localConfig;
    return (appDb.selectOnly(t)
          ..addColumns([t.subConfigKey])
          ..where(t.configKey.equals(key.key)))
        .watch()
        .map((rows) => rows.map((row) => int.tryParse(row.read(t.subConfigKey) ?? '')).whereType<int>().toSet());
  }

  static Stream<bool> watch(int gid) {
    final t = appDb.localConfig;
    return (appDb.select(t)..where((row) => row.configKey.equals(key.key) & row.subConfigKey.equals('$gid')))
        .watchSingleOrNull()
        .map((row) => row != null)
        .distinct();
  }

  static Future<void> setRead(int gid, bool read) async {
    if (read) {
      await localConfigService.write(configKey: key, subConfigKey: '$gid', value: '1');
    } else {
      await localConfigService.delete(configKey: key, subConfigKey: '$gid');
    }
  }
}
