import 'package:jhentai/src/service/gallery_read_marks.dart';
import 'package:jhentai/src/pages/gallery/simple/gallery_page_logic.dart';
import 'dart:async';
import 'package:jhentai/src/setting/preference_setting.dart';
import 'package:jhentai/src/widget/eh_gallery_collection.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:jhentai/src/database/database.dart';
import 'package:jhentai/src/database/dao/gallery_history_dao.dart';
import 'package:jhentai/src/model/search_config.dart';
import 'package:jhentai/src/model/gallery_url.dart';
import 'package:jhentai/src/model/gallery_image_page_url.dart';
import 'package:jhentai/src/service/path_service.dart';
import 'package:jhentai/src/service/storage_service.dart';
import 'package:jhentai/src/widget/gallery_presets.dart';
import 'package:jhentai/src/widget/open_gallery_url.dart';

class TempPaths extends PathProviderPlatform {
  @override
  Future<String?> getApplicationDocumentsPath() async => pathService.tempDir.path;
}

void check(bool condition, String message) {
  if (!condition) throw StateError(message);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (d) {
    FlutterError.dumpErrorToConsole(d);
    exit(2);
  };
  final dir = await Directory.systemTemp.createTemp('desktop-check-');
  pathService.tempDir = dir;
  pathService.appSupportDir = dir;
  PathProviderPlatform.instance = TempPaths();
  await storageService.doInitBean();
  final prefs = PreferenceSetting()..applyBeanConfig('{}');
  check(prefs.readGrayscale.value == 75, 'old preference default');
  prefs.readGrayscale.value = 87;
  check((PreferenceSetting()..applyBeanConfig(prefs.toConfigString())).readGrayscale.value == 87, 'grayscale persistence');
  check(readGalleryFilter(0) == null, 'no filter');
  check(readGalleryFilter(50) == const ColorFilter.matrix([
    .6065, .3575, .036, 0, 0, .1065, .5 + .3575, .036, 0, 0, .1065, .3575, .536, 0, 0, 0, 0, 0, 1, 0
  ]), 'previous half strength');
  check(readGalleryFilter(100) == const ColorFilter.matrix([
    .213,.715,.072,0,0, .213,.715,.072,0,0, .213,.715,.072,0,0, 0,0,0,1,0
  ]), 'full grayscale');
  print('Grayscale checks passed');
  final c =
      SearchConfig(minimumRating: 4, includeMisc: false, keyword: '"full color" -sample', tags: [TagData(namespace: 'language', key: 'japanese')]);
  final logic = GalleryPageLogic();
  check(parseReaderLink(' https://exhentai.org/g/123/0123456789/?p=1 ') is GalleryUrl, 'gallery');
  check(parseReaderLink('https://e-hentai.org/s/abcdefghij/123-45') is GalleryImagePageUrl, 'page');
  for (final v in ['https://example.org/g/123/0123456789/', 'https://exhentai.org/g/123/0123456789xyz', 'bad'])
    check(parseReaderLink(v) == null, 'reject invalid URL');
  print('URL tests passed');
  final ids = StreamIterator(GalleryReadMarks.watchAll());
  check(await ids.moveNext() && ids.current.isEmpty, 'initial');
  await GalleryHistoryDao.replaceHistory(GalleryHistoryV2Data(gid: 123, jsonBody: '{}', lastReadTime: '1'));
  check(!await GalleryReadMarks.watch(123).first, 'details alone');
  await GalleryReadMarks.setRead(123, true);
  check(await ids.moveNext() && ids.current.contains(123), 'read');
  await GalleryReadMarks.setRead(123, true);
  await GalleryHistoryDao.deleteAllHistory();
  check(await GalleryReadMarks.watch(123).first && !await GalleryReadMarks.watch(456).first, 'independent');
  await GalleryReadMarks.setRead(123, false);
  check(!await GalleryReadMarks.watch(123).first && (await GalleryReadMarks.watchAll().first).isEmpty, 'unread');
  await ids.cancel();
  await appDb.close();
  print('Read mark tests passed');
  final bar = GalleryPresets(logic);
  await bar.save({for (int i = 0; i < 15; i++) 'My preset $i': jsonEncode(c)});
  await Future<void>.delayed(const Duration(milliseconds: 250));
  final stored = jsonDecode(File('${dir.path}/jhentai.gs').readAsStringSync())['desktop.galleryPresets.v1'];
  check(stored.length == 15 && jsonEncode(SearchConfig.fromJson(jsonDecode(stored['My preset 2']))) == jsonEncode(c), 'disk round trip');
  for (final w in [220.0, 380.0, 760.0]) {
    runApp(MaterialApp(home: Scaffold(body: SizedBox(width: w, child: GalleryPresets(logic)))));
    await Future<void>.delayed(const Duration(milliseconds: 350));
    await WidgetsBinding.instance.endOfFrame;
  }
  print('Preset persistence and toolbar layout tests passed');
  await dir.delete(recursive: true);
  exit(0);
}
