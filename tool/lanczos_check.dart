// Run with flutter_tester on a debug kernel containing this entry point.
// Captures raw, lossless RGBA frames for comparison with a Jinc reference.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:jhentai/src/setting/read_setting.dart';
import 'package:jhentai/src/widget/lanczos_page.dart';

void verifySettings() {
  final old = jsonDecode(ReadSetting().toConfigString()) as Map<String, dynamic>;
  old.remove('enableLanczos');
  old.remove('lanczosAntiRingPercent');
  for (final key in ['upFilter', 'downFilter', 'upBlur', 'downBlur']) {
    old.remove(key);
  }
  final settings = ReadSetting()..applyBeanConfig(jsonEncode(old));
  if (!settings.enableLanczos.value || settings.lanczosAntiRingPercent.value != 80) {
    throw StateError('Unexpected defaults for existing settings');
  }
  if (settings.upFilter.value != 0 || settings.downFilter.value != 1 || settings.upBlur.value != 100 || settings.downBlur.value != 115)
    throw StateError('Migration');
  settings.upFilter.value = 4;
  settings.downFilter.value = 2;
  settings.upBlur.value = 95;
  settings.downBlur.value = 125;
  settings.enableLanczos.value = false;
  settings.lanczosAntiRingPercent.value = 25;
  final restored = ReadSetting()..applyBeanConfig(settings.toConfigString());
  if (restored.enableLanczos.value || restored.lanczosAntiRingPercent.value != 25) {
    throw StateError('Unexpected settings after round trip');
  }
  if (restored.upFilter.value != 4 || restored.downFilter.value != 2 || restored.upBlur.value != 95 || restored.downBlur.value != 125)
    throw StateError('Persistence');
  print('Settings defaults and round trip passed');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    FlutterError.dumpErrorToConsole(details);
    exit(2);
  };
  verifySettings();
  final bytes = Uint8List(52 * 68 * 4);
  for (int i = 0; i < bytes.length; i += 4) {
    final x = i ~/ 4 % 52, y = i ~/ 208;
    bytes[i] = (x * 37 + y * 63) % 256;
    bytes[i + 1] = x < 6 ? 65 : 190;
    bytes[i + 2] = 135;
    bytes[i + 3] = 255;
  }
  final result = Completer<ui.Image>();
  ui.decodeImageFromPixels(bytes, 52, 68, ui.PixelFormat.rgba8888, result.complete);
  final image = await result.future;
  final key = GlobalKey();
  Future<void> capture(String name, double factor, double strength, {double zoom = 1, int up = 0, int down = 1, double blur = 1.15}) async {
    final size = Size(52 * factor, 68 * factor);
    runApp(MediaQuery(
      data: const MediaQueryData(devicePixelRatio: 1),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: size.width * zoom,
              height: size.height * zoom,
              child: Transform.scale(
                scale: zoom,
                child: Center(
                  child: RepaintBoundary(
                    child: LanczosPage(
                        image: image,
                        width: size.width,
                        height: size.height,
                        scale: 1,
                        antiRing: strength,
                        upFilter: up,
                        downFilter: down,
                        downBlur: blur),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ));
    for (int i = 0; i < 5; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 45));
      WidgetsBinding.instance.scheduleFrame();
      await WidgetsBinding.instance.endOfFrame;
    }
    final box = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final frame = await box.toImage();
    final data = (await frame.toByteData())!;
    File('$name.rgba').writeAsBytesSync(data.buffer.asUint8List());
    print('$name ${frame.width}x${frame.height}');
    frame.dispose();
  }

  await capture('native', 1, .8);
  await capture('lanczos', 3, .8);
  await capture('unclamped', 3, 0);
  await capture('clamped', 3, 1);
  await capture('zoom', 1, .8, zoom: 2);
  await capture('restored', 1, .8);
  for (int i = 0; i < 6; i++) {
    await capture('up$i', 2, .8, up: i);
    await capture('down$i', .75, .8, down: i, blur: i == 1 ? 1.15 : 1.0);
  }
  await capture('half', .5, .8);
  await capture('quarter', .25, .8);
  await capture('system', .75, .8, down: 6);
  exit(0);
}
