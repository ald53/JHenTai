import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../config/ui_config.dart';
import '../model/gallery.dart';
import '../service/local_favorites.dart';

class LocalFavoriteBadge extends StatelessWidget {
  final int gid;
  const LocalFavoriteBadge({super.key, required this.gid});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: localFavorites,
      builder: (_, __) {
        final group = localFavorites.groupFor(gid);
        if (group == null) return const SizedBox.shrink();
        return Tooltip(
            message: "${'localFavorites'.tr} · ${group.name}",
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Icon(Icons.bookmark, size: 13, color: UIConfig.favoriteTagColor[group.color])));
      });
}

Future<String?> editFavoriteGroup(BuildContext context, [String? id]) async {
  final group = localFavorites.groups[id];
  var name = group?.name ?? '';
  var color = group?.color ?? 4;
  const colors = UIConfig.favoriteTagColor;
  final result = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(builder: (context, refresh) {
            final valid =
                name.isNotEmpty && !localFavorites.groups.entries.any((e) => e.key != id && e.value.name.toLowerCase() == name.toLowerCase());
            return AlertDialog(
                title: Text((group == null ? 'newFavoriteGroup' : 'localFavorites').tr),
                scrollable: true,
                content: SizedBox(
                    width: 300,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      TextFormField(
                          initialValue: group?.name,
                          autofocus: true,
                          maxLength: 60,
                          decoration: InputDecoration(labelText: 'groupName'.tr),
                          onChanged: (value) => refresh(() => name = value.trim())),
                      Wrap(children: [
                        for (var i = 0; i < colors.length; i++)
                          IconButton(
                              onPressed: () => refresh(() => color = i),
                              tooltip: '#${colors[i].toARGB32().toRadixString(16).substring(2).toUpperCase()}',
                              icon: Icon(color == i ? Icons.check_circle : Icons.circle, color: colors[i], size: 30))
                      ])
                    ])),
                actions: [
                  if (id != null && !localFavorites.entries.values.any((e) => e.group == id))
                    TextButton(onPressed: () => Navigator.pop(context, false), child: Text('delete'.tr)),
                  TextButton(onPressed: () => Navigator.pop(context), child: Text('cancel'.tr)),
                  FilledButton(onPressed: valid ? () => Navigator.pop(context, true) : null, child: Text('OK'.tr))
                ]);
          }));
  if (result == true) return localFavorites.saveGroup(id, name, color);
  if (result == false && id != null) await localFavorites.deleteEmptyGroup(id);
  return null;
}

Future<void> chooseLocalFavorite(BuildContext context, Gallery gallery) async {
  final current = localFavorites.entries[gallery.gid]?.group;
  final choice = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(title: Text('localFavorites'.tr), children: [
            for (final g in localFavorites.groups.entries)
              ListTile(
                  leading: Icon(Icons.bookmark, color: UIConfig.favoriteTagColor[g.value.color]),
                  title: Text(g.value.name),
                  trailing: current == g.key ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.pop(context, g.key)),
            ListTile(
                leading: const Icon(Icons.create_new_folder_outlined),
                title: Text('newFavoriteGroup'.tr),
                onTap: () async {
                  final id = await editFavoriteGroup(context);
                  if (context.mounted && id != null) Navigator.pop(context, id);
                }),
            if (current != null)
              ListTile(leading: const Icon(Icons.bookmark_remove_outlined), title: Text('delete'.tr), onTap: () => Navigator.pop(context, '')),
          ]));
  if (choice != null && choice != current) await localFavorites.assign(gallery, choice.isEmpty ? null : choice);
}
