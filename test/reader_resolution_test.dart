import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhentai/src/model/gallery_image.dart';
import 'package:jhentai/src/service/path_service.dart';
import 'package:jhentai/src/setting/read_setting.dart';
import 'package:jhentai/src/widget/eh_image.dart';
import 'package:jhentai/src/widget/lanczos_page.dart';
import 'package:path/path.dart' as p;

void main() {
  testWidgets('Windows reader updates an open page and reports physical pixels across zoom', (tester) async {
    final oldPaths = pathService;
    final oldSettings = readSetting;
    final temp = Directory.systemTemp.createTempSync('reader-scale-');
    addTearDown(() {
      pathService = oldPaths;
      readSetting = oldSettings;
      temp.deleteSync(recursive: true);
      tester.view.resetDevicePixelRatio();
    });
    tester.view.devicePixelRatio = 1.5;
    pathService = PathService()..appSupportDir = temp;
    readSetting = ReadSetting();
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(const Color(0xffabcdef), BlendMode.src);
      final picture = recorder.endRecording();
      final source = await picture.toImage(200, 100);
      final bytes = await source.toByteData(format: ui.ImageByteFormat.png);
      File(p.join(temp.path, 'page.png')).writeAsBytesSync(bytes!.buffer.asUint8List());
      source.dispose();
      picture.dispose();
    });
    final labels = <String>[];
    final page = EHImage(
      galleryImage: GalleryImage(url: '', path: 'page.png'),
      containerWidth: 100,
      containerHeight: 100,
      completedWidgetBuilder: (_) => null,
      onReaderResolution: labels.add,
    );
    Future<void> show(double zoom) async {
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 1.5),
        child: Directionality(textDirection: TextDirection.ltr, child: Center(child: Transform.scale(scale: zoom, child: page))),
      ));
      await tester.pump();
    }

    await show(1);
    for (int i = 0; i < 50 && labels.isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(labels, contains('200×100 → 150×75'));
    LanczosPage current() => tester.widget<LanczosPage>(find.byType(LanczosPage));
    readSetting.downBlur.value = 129;
    readSetting.upFilter.value = 4;
    await tester.pump();
    expect(current().downBlur, 1.29);
    expect(current().upFilter, 4);
    await show(2);
    expect(labels.last, '200×100 → 300×150');
    readSetting.enableLanczos.value = false;
    await show(3);
    expect(current().upFilter, 6);
    expect(labels.last, '200×100 → 450×225');
    await tester.pumpWidget(const SizedBox());
  }, skip: !Platform.isWindows);
}
