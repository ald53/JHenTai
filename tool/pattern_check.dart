import 'dart:io';
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:jhentai/src/widget/lanczos_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (d) {
    FlutterError.dumpErrorToConsole(d);
    exit(2);
  };
  const n = 120;
  final data = Uint8List(n * n * 4);
  for (var i = 0; i < n * n; i++) {
    final x = i % n, y = i ~/ n;
    final v = (y < n ~/ 2 ? x : x + y) % 2 * 255;
    data.fillRange(4 * i, 4 * i + 3, v);
    data[4 * i + 3] = 255;
  }
  final source = Completer<ui.Image>();
  ui.decodeImageFromPixels(data, n, n, ui.PixelFormat.rgba8888, source.complete);
  final image = await source.future;
  final key = GlobalKey();
  for (final width in [90, 66, 42, 24]) {
    for (final mode in [1, 6]) {
      final side = width.toDouble();
      runApp(MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 1),
          child: Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                  child: RepaintBoundary(
                      key: key,
                      child: SizedBox.square(
                          dimension: side,
                          child: LanczosPage(image: image, width: side, height: side, scale: 1, antiRing: .8, downFilter: mode)))))));
      for (int i = 0; i < 4; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 70));
        await WidgetsBinding.instance.endOfFrame;
      }
      final captured = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage();
      final b = (await captured.toByteData())!.buffer.asUint8List();
      captured.dispose();
      var absError = 0.0;
      int samples = 0;
      for (int y = 3; y < width - 3; y++) {
        for (int x = 3; x < width - 3; x++) {
          if ((y - width ~/ 2).abs() < 3) continue;
          absError += (b[4 * (y * width + x)] - 127.5).abs();
          samples++;
        }
      }
      print('Pattern reduction 120 to $width mode $mode. Mean deviation from gray: ${absError / samples}');
    }
  }
  exit(0);
}
