import 'dart:collection';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/pages/favorite/favorite_page.dart';
import 'package:jhentai/src/widget/local_favorite_controls.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhentai/src/database/database.dart';
import 'package:jhentai/src/enum/config_type_enum.dart';
import 'package:jhentai/src/model/gallery.dart';
import 'package:jhentai/src/model/gallery_image.dart';
import 'package:jhentai/src/model/gallery_url.dart';
import 'package:jhentai/src/model/config.dart';
import 'package:jhentai/src/service/cloud_service.dart';
import 'package:jhentai/src/service/isolate_service.dart';
import 'package:jhentai/src/service/local_favorites.dart';
import 'package:jhentai/src/service/log.dart';

import 'package:jhentai/src/service/local_config_service.dart';
import 'package:jhentai/src/enum/config_enum.dart';

// Keep Drift's background work outside the widget tests' fake clock.
class _WidgetConfig extends LocalConfigService {
  @override
  Future<String?> read({required ConfigEnum configKey, String subConfigKey = ''}) async => null;
  @override
  Future<int> write({required ConfigEnum configKey, String subConfigKey = '', required String value}) async => 1;
  @override
  Future<bool> delete({required ConfigEnum configKey, String subConfigKey = ''}) async => true;
}

class _TestLog extends LogService {
  @override
  void info(Object msg, [bool withStack = false]) {}
}

class _Codec extends IsolateService {
  @override
  Future<String> jsonEncodeAsync(Object object) async => jsonEncode(object);
  @override
  Future<dynamic> jsonDecodeAsync(String string) async => jsonDecode(string);
}

Gallery gallery(int id) => Gallery(
      galleryUrl: GalleryUrl(isEH: true, gid: id, token: 'abcdefghij'),
      title: 'Example',
      category: 'Other',
      cover: GalleryImage(url: 'https://example.org/image'),
      rating: 4.5,
      hasRated: false,
      favoriteTagIndex: 3,
      favoriteTagName: 'Server only',
      publishTime: '2026-01-01 00:00',
      isExpunged: false,
      tags: LinkedHashMap(),
    );

void main() {
  setUp(() async {
    log = _TestLog();
    isolateService = _Codec();
    appDb = AppDb.forTesting(NativeDatabase.memory());
    await appDb.customSelect("SELECT 1").get();
  });
  tearDown(() async {
    localFavorites.groups.clear();
    localFavorites.entries.clear();
    localConfigService = LocalConfigService();
    Get.reset();
    await appDb.close();
  });

  testWidgets('signed out users can create a local group from Favorites', (tester) async {
    localConfigService = _WidgetConfig();
    await tester.pumpWidget(const GetMaterialApp(home: FavoritePage()));
    await tester.pumpAndSettle();
    expect(find.text('local'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.create_new_folder_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Reading');
    await tester.pump();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Reading'), findsOneWidget);
  });

  testWidgets('bookmark updates when a local group is selected or removed', (tester) async {
    localConfigService = _WidgetConfig();
    final id = await localFavorites.saveGroup(null, 'Books', 4);
    final item = gallery(123);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: LocalFavoriteBadge(gid: 123))));
    expect(find.byIcon(Icons.bookmark), findsNothing);
    await localFavorites.assign(item, id);
    await tester.pump();
    expect(find.byIcon(Icons.bookmark), findsOneWidget);
    await localFavorites.assign(item, null);
    await tester.pump();
    expect(find.byIcon(Icons.bookmark), findsNothing);
  });

  test('move, rename, recolor and remove independently of server favorites', () async {
    final a = await localFavorites.saveGroup(null, 'First', 1);
    final b = await localFavorites.saveGroup(null, 'Second', 2);
    final item = gallery(123);
    await localFavorites.assign(item, a);
    await localFavorites.deleteEmptyGroup(a);
    expect(localFavorites.groups, contains(a));
    await localFavorites.assign(item, b);
    await localFavorites.saveGroup(b, 'Renamed', 9);
    await localFavorites.deleteEmptyGroup(a);
    final loaded = LocalFavorites();
    await loaded.doInitBean();
    expect(loaded.groups.length, 1);
    expect(loaded.groupFor(123), (name: 'Renamed', color: 9));
    await loaded.assign(item, null);
    expect(item.favoriteTagIndex, 3);
    final restarted = LocalFavorites();
    await restarted.doInitBean();
    expect(restarted.entries, isEmpty);
  });

  test('backup round trip merges favorites and includes empty groups', () async {
    final id = await localFavorites.saveGroup(null, 'Books', 4);
    await localFavorites.saveGroup(null, 'Empty', 0);
    await localFavorites.assign(gallery(123), id);
    final backup = await cloudConfigService.getLocalConfig(CloudConfigTypeEnum.localFavorites);
    final config = CloudConfig.fromJson(jsonDecode(jsonEncode(backup)));
    for (final field in ['isFavorite', 'favoriteTagIndex', 'favoriteTagName', 'Server only']) {
      expect(config.config, isNot(contains(field)));
    }
    await localFavorites.assign(gallery(123), null);
    await localFavorites.deleteEmptyGroup(id);
    final other = await localFavorites.saveGroup(null, 'Other', 1);
    await localFavorites.assign(gallery(456), other);
    await cloudConfigService.importConfig(config);
    final loaded = LocalFavorites();
    await loaded.doInitBean();
    expect(loaded.groups.length, 3);
    expect(loaded.groupFor(123), (name: 'Books', color: 4));
    expect(loaded.groupFor(456)?.name, 'Other');
    expect(loaded.entries[123]?.gallery.isFavorite, false);
    expect(loaded.entries[123]?.gallery.token, 'abcdefghij');
  });
}
