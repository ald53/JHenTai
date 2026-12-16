import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/pages/gallery/simple/gallery_page_logic.dart';
import 'package:jhentai/src/pages/gallery/simple/gallery_page_state.dart';
import '../../base/base_page.dart';
import '../../../widget/gallery_presets.dart';
import '../../../widget/open_gallery_url.dart';

/// For desktop layout
class GalleryPage extends BasePage {
  const GalleryPage({Key? key}) : super(key: key, showFilterButton: true, showScroll2TopButton: true);

  @override
  AppBar buildAppBar(BuildContext context) => AppBar(
      title: Align(alignment: Alignment.centerRight, child: GalleryPresets(logic)),
      actions: [IconButton(tooltip: 'Open gallery (Ctrl+L)', icon: const Icon(Icons.link), onPressed: openReaderLink), ...buildAppBarActions()]);
  @override
  Widget buildGalleryCollection(BuildContext context, {Set<int> visited = const {}}) => ValueListenableBuilder<bool>(
      valueListenable: dimVisited,
      builder: (context, enabled, _) => !enabled
          ? super.buildGalleryCollection(context)
          : StreamBuilder<Set<int>>(
              stream: logic.visitedIds, builder: (context, snapshot) => super.buildGalleryCollection(context, visited: snapshot.data ?? const {})));

  @override
  GalleryPageLogic get logic => Get.put<GalleryPageLogic>(GalleryPageLogic(), permanent: true);

  @override
  GalleryPageState get state => Get.find<GalleryPageLogic>().state;
}
