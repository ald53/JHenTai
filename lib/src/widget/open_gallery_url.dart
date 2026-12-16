import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../model/gallery_url.dart';
import '../model/gallery_image_page_url.dart';
import '../pages/details/details_page_logic.dart';
import '../pages/gallery_image/gallery_image_page_logic.dart';
import '../routes/routes.dart';
import '../setting/user_setting.dart';
import '../utils/route_util.dart';

Object? parseReaderLink(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || !['https', 'http'].contains(uri.scheme) || !['exhentai.org', 'e-hentai.org'].contains(uri.host)) return null;
  final path = uri.path;
  if (!RegExp(r'^/(?:g/[0-9]{1,16}/[a-z0-9]{10}|s/[a-z0-9]{10}/[0-9]{1,16}-[0-9]{1,9})/?$').hasMatch(path)) return null;
  final link = 'https://${uri.host}$path';
  return GalleryUrl.tryParse(link) ?? GalleryImagePageUrl.tryParse(link);
}

Future<void> openReaderLink() async {
  if (Get.isDialogOpen == true || isRouteAtTop(Routes.lock)) return;
  String? error;
  String value = '';
  final link = await Get.dialog<Object>(StatefulBuilder(builder: (context, update) {
    void submit() {
      final parsed = parseReaderLink(value);
      if (parsed == null) {
        update(() => error = 'Paste a valid gallery or image URL');
        return;
      }
      if (!userSetting.hasLoggedIn() && (parsed is GalleryUrl ? !parsed.isEH : !(parsed as GalleryImagePageUrl).isEH)) {
        update(() => error = 'Sign in to access ExHentai');
        return;
      }
      Navigator.pop(context, parsed);
    }

    return AlertDialog(
        title: const Text('Open gallery'),
        content: SizedBox(
            width: 460,
            child: TextField(
                autofocus: true,
                decoration: InputDecoration(labelText: 'Gallery or image URL', errorText: error),
                onChanged: (s) => value = s,
                onSubmitted: (_) => submit())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: submit, child: const Text('Open'))
        ]);
  }));
  if (isRouteAtTop(Routes.lock)) return;
  if (link is GalleryUrl) toRoute(Routes.details, arguments: DetailsPageArgument(galleryUrl: link), offAllBefore: false, preventDuplicates: false);
  if (link is GalleryImagePageUrl)
    toRoute(Routes.imagePage, arguments: GalleryImagePageArgument(galleryImagePageUrl: link), offAllBefore: false, preventDuplicates: false);
}
