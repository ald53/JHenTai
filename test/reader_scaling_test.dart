import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhentai/src/widget/lanczos_page.dart';

void main() {
  testWidgets('Each reader filter responds to blur only in its scaling direction', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    const n = 120;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(const Color(0xffffffff), BlendMode.src);
    final ink = Paint()..color = const Color(0xff000000);
    for (int y = 0; y < n; y++) {
      for (int x = 0; x < n; x++) {
        if ((x + y ~/ 3) % (3 + y ~/ 12) < 2) {
          canvas.drawRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1), ink);
        }
      }
    }
    final picture = recorder.endRecording();
    final image = picture.toImageSync(n, n);
    picture.dispose();
    addTearDown(image.dispose);
    final key = GlobalKey();
    Future<List<int>> capture(double side, int mode, double blur, {double zoom = 1}) async {
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 1),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: RepaintBoundary(key: key, child: Transform.scale(
            scale: zoom, child: SizedBox.square(dimension: side, child: LanczosPage(
              image: image, width: side, height: side, scale: 1, antiRing: .8,
              upFilter: side * zoom > n ? mode : 6, downFilter: side * zoom <= n ? mode : 6,
              upBlur: blur, downBlur: blur,
            )),
          ))),
        ),
      ));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump();
      await tester.pump();
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      return (await tester.runAsync(() async {
        final result = await boundary.toImage();
        final data = (await result.toByteData())!.buffer.asUint8List();
        result.dispose();
        return [for (int i = 0; i < data.length; i += 4) data[i]];
      }))!;
    }

    double difference(List<int> a, List<int> b) {
      return List.generate(a.length, (i) => (a[i] - b[i]).abs()).reduce((x, y) => x + y) / a.length;
    }

    for (final side in [240.0, 120.0, 90.0, 48.0, 24.0]) {
      final changes = <double>[];
      final defaults = <List<int>>[];
      for (int mode = 0; mode < 7; mode++) {
        changes.add(difference(await capture(side, mode, .85), await capture(side, mode, 1.30)));
        if (side == 240 || side == 90) {
          defaults.add(await capture(side, mode, 1));
        }
      }
      debugPrint('side $side: ${changes.map((v) => v.toStringAsFixed(2))}');
      expect(changes.last, 0);
      expect(changes.take(6), everyElement(side == n ? equals(0) : greaterThan(0)));
      if (defaults.isNotEmpty) {
        for (int i = 0; i < defaults.length; i++) {
          for (int j = 0; j < i; j++) {
            expect(difference(defaults[i], defaults[j]), greaterThan(0), reason: 'Modes $i and $j at $side');
          }
        }
        debugPrint('Sharp vs regular: ${difference(defaults[0], defaults[5])}');
        debugPrint('Soft vs regular: ${difference(defaults[1], defaults[5])}');
        debugPrint('One step: ${difference(defaults[5], await capture(side, 5, 1.01))}');
      }
    }
    final zoomed = await capture(90, 0, .85, zoom: 2);
    expect(difference(zoomed, await capture(90, 0, 1.30, zoom: 2)), greaterThan(0));
  });
}
