import 'dart:convert';
import 'package:uuid/uuid.dart';
import 'package:flutter/foundation.dart';
import '../database/database.dart' show appDb;
import '../enum/config_enum.dart';
import '../model/gallery.dart';
import 'jh_service.dart';
import 'local_config_service.dart';

final localFavorites = LocalFavorites();

typedef FavoriteGroup = ({String name, int color});
typedef LocalFavorite = ({Gallery gallery, String group, int added});

class LocalFavorites extends ChangeNotifier with JHLifeCircleBeanErrorCatch implements JHLifeCircleBean {
  static const key = ConfigEnum.localFavorites;
  final groups = <String, FavoriteGroup>{};
  final entries = <int, LocalFavorite>{};

  @override
  Future<void> doInitBean() async {
    final rows = await localConfigService.readWithAllSubKeys(configKey: key);
    for (final row in rows) {
      _merge([jsonDecode(row.value)]);
    }
  }

  @override
  Future<void> doAfterBeanReady() async {}

  FavoriteGroup? groupFor(int gid) => groups[entries[gid]?.group];

  void _merge(List rows) {
    for (final row in rows) {
      final String id = row['group'];
      if (row.containsKey('gallery')) {
        final gallery = Gallery.fromJson(row['gallery'])
          ..favoriteTagIndex = null
          ..favoriteTagName = null;
        entries[gallery.gid] = (gallery: gallery, group: id, added: row['added'] as int);
      } else {
        final int color = row['color'];
        final String name = row['name'];
        if (color < 0 || color >= 10 || name.trim().isEmpty) throw const FormatException('Invalid favorite group');
        groups[id] = (name: name, color: color);
      }
    }
  }

  // A gallery can also be favorited online. Keep that state out of local data.
  Map<String, dynamic> _localGallery(Gallery gallery) => gallery.toJson()
    ..remove('isFavorite')
    ..remove('favoriteTagIndex')
    ..remove('favoriteTagName');

  Map<String, dynamic> snapshot() => {
        for (final g in groups.entries) 'group/${g.key}': {'group': g.key, 'name': g.value.name, 'color': g.value.color},
        for (final e in entries.values) '${e.gallery.gid}': {'gallery': _localGallery(e.gallery), 'group': e.group, 'added': e.added},
      };

  Future<void> restore(List rows) async {
    final incoming = LocalFavorites().._merge(rows);
    if (incoming.entries.values.any((e) => !incoming.groups.containsKey(e.group))) {
      throw const FormatException('Missing favorite group');
    }
    await appDb.transaction(() async {
      for (final row in incoming.snapshot().entries) {
        await _write(row.key, row.value);
      }
    });
    groups.addAll(incoming.groups);
    entries.addAll(incoming.entries);
    notifyListeners();
  }

  Future<int> _write(String id, Object value) => localConfigService.write(configKey: key, subConfigKey: id, value: jsonEncode(value));

  Future<String> saveGroup(String? existing, String name, int color) async {
    final id = existing ?? const Uuid().v4();
    await _write('group/$id', {'group': id, 'name': name, 'color': color});
    groups[id] = (name: name, color: color);
    notifyListeners();
    return id;
  }

  Future<void> deleteEmptyGroup(String id) async {
    if (entries.values.any((e) => e.group == id)) return;
    await localConfigService.delete(configKey: key, subConfigKey: 'group/$id');
    groups.remove(id);
    notifyListeners();
  }

  Future<void> assign(Gallery gallery, String? group) async {
    final id = gallery.gid;
    if (group == null) {
      await localConfigService.delete(configKey: key, subConfigKey: '$id');
      entries.remove(id);
    } else {
      if (!groups.containsKey(group)) return;
      final added = DateTime.now().microsecondsSinceEpoch;
      final value = jsonEncode({'gallery': _localGallery(gallery), 'group': group, 'added': added});
      final row = jsonDecode(value);
      await localConfigService.write(configKey: key, subConfigKey: '$id', value: value);
      _merge([row]);
    }
    notifyListeners();
  }
}
