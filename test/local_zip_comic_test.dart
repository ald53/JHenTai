import 'dart:io';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/service/gallery_download/download_path_resolver.dart';
import 'package:jhentai/src/service/local_gallery_service.dart';
import 'package:jhentai/src/service/log.dart';
import 'package:jhentai/src/service/path_service.dart';
import 'package:jhentai/src/setting/download_setting.dart';
import 'package:jhentai/src/utils/local_zip_comic.dart';
import 'package:path/path.dart' as p;

class _QuietLog extends LogService {
  @override
  void info(Object msg, [bool withStack = false]) {}
}

void main() {
  late Directory root;
  late Directory staging;
  late String cache;

  setUp(() {
    root = Directory.systemTemp.createTempSync('jh-zip-test-');
    staging = root.createTempSync('pages-');
    cache = p.join(root.path, 'covers');
  });

  tearDown(() => root.deleteSync(recursive: true));

  final sample = File('test.zip').absolute;
  if (sample.existsSync()) {
    test('local sample uses the first page as its cover', () async {
      final covers = await LocalZipComic.covers([sample.path], cache);
      expect(covers, contains(sample.path));
      final pages = await LocalZipComic.unpack(sample.path, staging);
      final coverHash = sha256.convert(File(covers[sample.path]!).readAsBytesSync());
      expect(coverHash, sha256.convert(pages.first.readAsBytesSync()));
      final codec = await ui.instantiateImageCodec(File(covers[sample.path]!).readAsBytesSync(), targetWidth: 128);
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 128);
      frame.image.dispose();
      codec.dispose();
    });
  }

  File comic(String name, Map<String, List<int>> entries) {
    final archive = Archive();
    entries.forEach((path, bytes) {
      archive.addFile(ArchiveFile(path, bytes.length, bytes)..compress = !path.endsWith('.png'));
    });
    return File(p.join(root.path, name))..writeAsBytesSync(ZipEncoder().encode(archive)!);
  }

  test('uses the first natural page for the cover and reads nested images in order', () async {
    final source = comic('Book.ZIP', {
      'chapter10/1.JPG': [10],
      'chapter2/10.webp': [3],
      'chapter2/2.png': [2],
      'chapter2/1.jpg': [1],
      '__MACOSX/._1.jpg': [0],
      'notes.txt': [0],
      '../escape.png': [0],
    });
    final covers = await LocalZipComic.covers([source.path], cache);
    expect(File(covers[source.path]!).readAsBytesSync(), [1]);
    expect(await LocalZipComic.covers([source.path], cache), covers);
    final pages = await LocalZipComic.unpack(source.path, staging);
    expect(pages.map((page) => page.readAsBytesSync().single), [1, 2, 3, 10]);
    expect(pages.every((page) => page.parent.path == staging.path), isTrue);
    expect(File(p.join(root.path, 'escape.png')).existsSync(), isFalse);
  });

  test('skips damaged and non-comic ZIPs without losing valid comics', () async {
    final broken = File(p.join(root.path, 'broken.zip'))..writeAsStringSync('not a zip');
    final text = comic('notes.zip', {'notes.txt': [1]});
    final book = comic('good.zip', {'1.gif': List.generate(70000, (i) => i % 251)});
    final covers = await LocalZipComic.covers([broken.path, text.path, book.path], cache);
    expect(covers.keys, [book.path]);
    expect(File(covers[book.path]!).lengthSync(), 70000);
    expect(Directory(cache).listSync(), hasLength(1));
  });

  test('Windows Local library discovers ZIP-only subfolders and resolves reader paths', () async {
    final oldLog = log;
    final oldPaths = pathService;
    final oldSettings = downloadSetting;
    addTearDown(() {
      log = oldLog;
      pathService = oldPaths;
      downloadSetting = oldSettings;
    });
    log = _QuietLog();
    pathService = PathService()
      ..tempDir = root
      ..appSupportDir = staging
      ..appDocDir = staging;
    final library = root.createTempSync('library-');
    final series = library.createTempSync('series-');
    downloadSetting = DownloadSetting()..extraGalleryScanPath = [library.path].obs;
    comic('Book.ZIP', {'10.jpg': [10], '2.png': [2]}).renameSync(p.join(series.path, 'Book.ZIP'));
    final service = LocalGalleryService();
    await service.refreshLocalGalleries();
    expect(service.rootDirectories, [library.path]);
    expect(service.path2SubDir[library.path], [series.path]);
    final book = service.path2GalleryDir[series.path]!.single;
    expect(book.isZip, isTrue);
    final pages = await service.getGalleryImages(book, staging);
    List<int> read(String path) => File(DownloadPathResolver.computeImageDownloadAbsolutePathFromRelativePath(path)).readAsBytesSync();
    expect(read(book.cover.path!), [2]);
    expect(pages.map((page) => read(page.path!).single), [2, 10]);
  }, skip: !Platform.isWindows);
}
