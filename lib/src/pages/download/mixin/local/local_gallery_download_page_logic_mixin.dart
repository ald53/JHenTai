import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/extension/string_extension.dart';
import 'package:path/path.dart';

import '../../../../config/ui_config.dart';
import '../../../../enum/config_enum.dart';
import '../../../../model/gallery_image.dart';
import '../../../../model/read_page_info.dart';
import '../../../../routes/routes.dart';
import '../../../../service/local_config_service.dart';
import '../../../../service/local_gallery_service.dart';
import '../../../../service/path_service.dart';
import '../../../../service/log.dart';
import '../../../../setting/read_setting.dart';
import '../../../../utils/process_util.dart';
import '../../../../utils/route_util.dart' as route;
import '../../../../utils/toast_util.dart';
import '../../../../widget/eh_alert_dialog.dart';
import '../../../../widget/eh_context_menu.dart';
import '../../../../widget/loading_state_indicator.dart';

mixin LocalGalleryDownloadPageLogicMixin on GetxController {
  final String bodyId = 'bodyId';

  String get currentPath;

  set currentPath(String value);

  bool get isAtRootPath => currentPath == LocalGalleryService.rootPath;

  int computeItemCount() {
    return isAtRootPath
        ? localGalleryService.rootDirectories.length
        : (localGalleryService.path2GalleryDir[currentPath]?.length ?? 0) + (localGalleryService.path2SubDir[currentPath]?.length ?? 0) + 1;
  }

  int computeCurrentDirectoryCount() {
    if (isAtRootPath) {
      return localGalleryService.rootDirectories.length;
    }

    return localGalleryService.path2SubDir[currentPath]?.length ?? 0;
  }

  String computeChildPath(int index) {
    if (isAtRootPath) {
      return localGalleryService.rootDirectories[index];
    }

    return localGalleryService.path2SubDir[currentPath]![index];
  }

  Future<void> handleRemoveItem(LocalGallery gallery) async {
    bool? result = await Get.dialog(EHDialog(title: 'deleteLocalGalleryHint'.tr + '?'));
    if (result == true) {
      doRemoveItem(gallery);
    }
  }

  Future<void> doRemoveItem(LocalGallery gallery) async {
    update([bodyId]);
  }

  void pushRoute(String dirName) {
    currentPath = join(currentPath, dirName);
    update([bodyId]);
  }

  void backRoute() {
    if (isAtRootPath) {
      return;
    }

    if (localGalleryService.rootDirectories.contains(currentPath)) {
      currentPath = LocalGalleryService.rootPath;
    } else {
      currentPath = Directory(currentPath).parent.path;
    }

    update([bodyId]);
  }

  bool _openingGallery = false;

  Future<void> goToReadPage(LocalGallery gallery) async {
    if (_openingGallery) {
      return;
    }
    if (readSetting.useThirdPartyViewer.isTrue && readSetting.thirdPartyViewerPath.value != null) {
      openThirdPartyViewer(gallery.path);
      return;
    }

    _openingGallery = true;
    Directory? staging;
    try {
      final progressKey = gallery.isZip ? gallery.path : gallery.cover.path!;
      final saved = await localConfigService.read(configKey: ConfigEnum.readIndexRecord, subConfigKey: progressKey);
      if (gallery.isZip) {
        toast('unpacking'.tr);
        staging = await pathService.tempDir.createTemp('JHenTaiZip-');
      }
      final List<GalleryImage> images = await localGalleryService.getGalleryImages(gallery, staging);
      if (images.isEmpty) {
        toast('getUnpackedImagesFailedMsg'.tr);
        return;
      }

      await route.toRoute(
        Routes.read,
        arguments: ReadPageInfo(
          mode: ReadMode.local,
          galleryTitle: gallery.title,
          initialIndex: (int.tryParse(saved ?? '') ?? 0).clamp(0, images.length - 1),
          pageCount: images.length,
          readProgressRecordStorageKey: progressKey,
          images: images,
          useSuperResolution: false,
        ),
      );
    } catch (error, stack) {
      log.error('Failed to open local gallery', error, stack);
      toast('getUnpackedImagesFailedMsg'.tr);
    } finally {
      _openingGallery = false;
      if (staging != null) {
        try {
          await staging.delete(recursive: true);
        } on FileSystemException catch (error) {
          log.error('Failed to clean up temporary comic pages', error);
        }
      }
    }
  }

  Future<void> handleRefreshLocalGallery() async {
    if (localGalleryService.loadingState == LoadingState.loading) {
      return;
    }

    int preCount = localGalleryService.allGalleries.length;

    localGalleryService.refreshLocalGalleries().then((_) {
      currentPath = LocalGalleryService.rootPath;
      update([bodyId]);
      toast('${'newGalleryCount'.tr}: ${localGalleryService.allGalleries.length - preCount}');
    });
  }

  void showBottomSheet(LocalGallery gallery, BuildContext context, {Offset? position}) {
    showEHContextMenu(
      context,
      position: position,
      actions: [
        EHContextMenuAction(
          text: 'delete'.tr,
          color: UIConfig.alertColor(context),
          onTap: () => handleRemoveItem(gallery),
        ),
      ],
    );
  }

  String transformDisplayPath(String path) {
    List<String> parts = path.split(separator);
    if (parts.length > 2) {
      return '.../${parts[parts.length - 2]}/${parts[parts.length - 1]}'.breakWord;
    } else {
      return path.breakWord;
    }
  }
}
