import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart' show InputFileStream, ZipDirectory, ZipFile, getCrc32;
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'file_util.dart';

/// ZIP entry names are used for ordering only. Never extract to a supplied path.
class LocalZipComic {
  static Future<Map<String, String>> covers(List<String> paths, String cache) => Isolate.run(() async {
        Directory(cache).createSync(recursive: true);
        final result = <String, String>{};
        for (final path in paths) {
          try {
            final stat = File(path).statSync();
            final key = sha256.convert(utf8.encode('$path:${stat.size}:${stat.modified.microsecondsSinceEpoch}'));
            final cover = File(p.join(cache, '$key.cover'));
            if (!cover.existsSync()) {
              final pending = File('${cover.path}.part');
              try {
                await _read(path, (index, extension) => pending, coverOnly: true);
                pending.renameSync(cover.path);
              } finally {
                if (pending.existsSync()) {
                  pending.deleteSync();
                }
              }
            }
            result[path] = cover.path;
          } catch (_) {
            // A damaged, encrypted or non-comic ZIP must not interrupt a scan.
            continue;
          }
        }
        return result;
      });

  static Future<List<File>> unpack(String path, Directory destination) => Isolate.run(
        () => _read(path, (index, extension) => File(p.join(destination.path, '$index$extension'))),
      );

  static Future<List<File>> _read(String path, File Function(int, String) output, {bool coverOnly = false}) async {
    final input = InputFileStream(path);
    try {
      final pages = ZipDirectory.read(input).fileHeaders.where((header) {
        final parts = header.filename.replaceAll('\\', '/').split('/');
        return FileUtil.isImageExtension(parts.last) &&
            !parts.any((part) => part.startsWith('.') || part == '__MACOSX') &&
            (header.externalFileAttributes! >> 16 & 0xf000) != 0xa000;
      }).toList()
        ..sort((a, b) => FileUtil.naturalCompare(a.filename, b.filename));

      if (pages.isEmpty || pages.length > 20000) {
        throw const FormatException('Invalid ZIP page count');
      }
      int total = 0;
      for (final page in pages) {
        total += page.uncompressedSize!;
        if (page.generalPurposeBitFlag & 1 != 0 ||
            !const [ZipFile.zipCompressionStore, ZipFile.zipCompressionDeflate].contains(page.compressionMethod) ||
            page.uncompressedSize! <= 0 ||
            page.uncompressedSize! > 128 * 1024 * 1024 ||
            total > 4 * 1024 * 1024 * 1024) {
          throw const FormatException('Unsupported ZIP comic');
        }
      }

      final files = <File>[];
      for (final page in pages) {
        final file = output(files.length, p.extension(page.filename).toLowerCase());
        final data = page.file!.rawContent!;
        Stream<List<int>> chunks() async* {
          while (!data.isEOS) {
            yield data.readBytes(16384).toUint8List();
          }
        }

        final bytes = page.compressionMethod == ZipFile.zipCompressionDeflate ? chunks().transform(ZLibCodec(raw: true).decoder) : chunks();
        final writer = file.openSync(mode: FileMode.write);
        try {
          int size = 0, crc = 0;
          await for (final chunk in bytes) {
            size += chunk.length;
            if (size > page.uncompressedSize!) {
              throw const FormatException('Invalid ZIP page size');
            }
            crc = getCrc32(chunk, crc);
            writer.writeFromSync(chunk);
          }
          if (size != page.uncompressedSize || crc != page.crc32) {
            throw const FormatException('Corrupt ZIP page');
          }
        } finally {
          writer.closeSync();
        }
        files.add(file);
        if (coverOnly) {
          break;
        }
      }
      return files;
    } finally {
      input.closeSync();
    }
  }
}
