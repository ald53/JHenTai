import '../../config/ui_config.dart';
import '../../extension/widget_extension.dart';
import 'package:flutter/cupertino.dart' show CupertinoSlidingSegmentedControl;
import '../../service/local_favorites.dart';
import '../../setting/style_setting.dart';
import '../../setting/user_setting.dart';
import '../../widget/eh_gallery_collection.dart';
import '../../widget/loading_state_indicator.dart';
import '../../widget/local_favorite_controls.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../base/base_page.dart';
import 'favorite_page_logic.dart';
import 'favorite_page_state.dart';

class FavoritePage extends BasePage {
  const FavoritePage({
    Key? key,
    bool showMenuButton = false,
    bool showTitle = false,
    String? name,
  }) : super(
          key: key,
          showMenuButton: showMenuButton,
          showJumpButton: true,
          showFilterButton: true,
          showScroll2TopButton: true,
          showTitle: showTitle,
          name: name,
        );

  @override
  FavoritePageLogic get logic => Get.put<FavoritePageLogic>(FavoritePageLogic(), permanent: true);

  @override
  FavoritePageState get state => Get.find<FavoritePageLogic>().state;

  @override
  Widget build(BuildContext context) {
    final controller = logic;
    return Obx(() => controller.showLocal.value
        ? Scaffold(
            appBar: buildAppBar(context),
            body: SafeArea(child: _LocalFavoritesView(controller: controller)),
          )
        : super.build(context));
  }

  @override
  AppBar buildAppBar(BuildContext context) {
    final local = Get.find<FavoritePageLogic>().showLocal.value;
    return AppBar(
      leading: showMenuButton ? buildAppBarMenuButton(context) : null,
      centerTitle: true,
      titleSpacing: 4,
      title: CupertinoSlidingSegmentedControl<bool>(
        groupValue: local,
        children: {
          false: Text('favoriteServer'.tr, maxLines: 1, overflow: TextOverflow.ellipsis),
          true: Text('local'.tr, maxLines: 1, overflow: TextOverflow.ellipsis),
        },
        onValueChanged: (value) {
          if (value == null || value == local) return;
          if (!value && !userSetting.hasLoggedIn()) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('needLoginToOperate'.tr)));
            return;
          }
          logic.showLocal.value = value;
          if (!value && state.galleries.isEmpty && state.loadingState == LoadingState.idle) {
            logic.loadMore();
          }
        },
      ),
      actions: local
          ? [
              IconButton(
                  tooltip: 'newFavoriteGroup'.tr, icon: const Icon(Icons.create_new_folder_outlined), onPressed: () => editFavoriteGroup(context)),
            ]
          : buildAppBarActions(),
    );
  }

  @override
  List<Widget> buildAppBarActions() {
    return [
      if (state.galleries.isNotEmpty) IconButton(icon: Icon(Icons.send, size: 20), onPressed: logic.handleTapJumpButton),
      if (state.galleries.isNotEmpty) IconButton(icon: const Icon(Icons.sort), onPressed: logic.handleChangeSortOrder),
      IconButton(icon: const Icon(Icons.filter_alt_outlined, size: 28), onPressed: logic.handleTapFilterButton),
    ];
  }
}

class _LocalFavoritesView extends StatefulWidget {
  final FavoritePageLogic controller;
  const _LocalFavoritesView({required this.controller});

  @override
  State<_LocalFavoritesView> createState() => _LocalFavoritesViewState();
}

class _LocalFavoritesViewState extends State<_LocalFavoritesView> {
  String? selected;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: localFavorites,
      builder: (context, _) {
        final active = localFavorites.groups.containsKey(selected) ? selected : null;
        final entries = localFavorites.entries.values.where((e) => active == null || e.group == active).toList()
          ..sort((a, b) => b.added.compareTo(a.added));
        final galleries = entries.map((e) => e.gallery).toList();
        return Column(children: [
          if (localFavorites.groups.isNotEmpty)
            SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(8),
                child: Row(children: [
                  ChoiceChip(label: Text('seeAll'.tr), selected: active == null, onSelected: (_) => setState(() => selected = null)),
                  for (final g in localFavorites.groups.entries)
                    Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: InputChip(
                            avatar: Icon(Icons.bookmark, size: 18, color: UIConfig.favoriteTagColor[g.value.color]),
                            label: Text(g.value.name),
                            selected: active == g.key,
                            showCheckmark: false,
                            onSelected: (_) => setState(() => selected = g.key),
                            deleteIcon: const Icon(Icons.edit_outlined, size: 16),
                            deleteButtonTooltipMessage: 'groupName'.tr,
                            onDeleted: () => editFavoriteGroup(context, g.key))),
                ])).enableMouseDrag(withScrollBar: false),
          Expanded(
              child: galleries.isEmpty
                  ? Center(child: Text('noData'.tr))
                  : CustomScrollView(key: ValueKey(active), slivers: [
                      EHGalleryCollection(
                          context: context,
                          galleries: galleries,
                          listMode: styleSetting.pageListMode[widget.controller.state.route] ?? styleSetting.listMode.value,
                          loadingState: LoadingState.success,
                          handleTapCard: widget.controller.handleTapGalleryCard,
                          handleLongPressCard: (gallery, _) => chooseLocalFavorite(context, gallery),
                          handleSecondaryTapCard: (gallery, _) => chooseLocalFavorite(context, gallery)),
                    ]))
        ]);
      });
}
