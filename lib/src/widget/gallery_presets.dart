import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../model/search_config.dart';
import '../pages/base/base_page_logic.dart';
import '../service/storage_service.dart';
import '../utils/toast_util.dart';
import 'eh_search_config_dialog.dart';
import 'loading_state_indicator.dart';

const _key = 'desktop.galleryPresets.v1';
final _presets = ValueNotifier<Map<String, String>>(Map<String, String>.from(storageService.read(_key) ?? {}));
final dimRead = ValueNotifier<bool>(storageService.read<bool>('desktop.dimVisited') ?? true);

class GalleryPresets extends StatelessWidget {
  final BasePageLogic logic;

  const GalleryPresets(this.logic, {super.key});

  String signature(SearchConfig c) => jsonEncode(c.toQueryParameters());

  Future<void> apply(SearchConfig config) async {
    final s = logic.state;
    await s.searchConfigInitCompleter.future;
    if (s.loadingState == LoadingState.loading || s.refreshState == LoadingState.loading) {
      toast('Please wait for the current page to load');
      return;
    }
    s.searchConfig = config;
    if (logic.useSearchConfig) await logic.saveSearchConfig(config);
    await logic.handleClearAndRefresh();
  }

  Future<void> save(Map<String, String> next) async {
    _presets.value = next;
    await storageService.write(_key, next);
  }

  Future<void> namePreset({String? old}) async {
    await logic.state.searchConfigInitCompleter.future;
    final encoded = old == null ? jsonEncode(logic.state.searchConfig) : _presets.value[old]!;
    String name = old ?? '';
    String? error;
    final result = await Get.dialog<String>(StatefulBuilder(builder: (context, update) {
      void submit() {
        final clean = name.trim();
        if (clean.isEmpty || clean.toLowerCase() == 'all' || _presets.value.keys.any((k) => k != old && k.toLowerCase() == clean.toLowerCase())) {
          update(() => error = 'Choose a unique name');
          return;
        }
        Navigator.pop(context, clean);
      }

      return AlertDialog(
        title: Text(old == null ? 'Save current filters' : 'Rename preset'),
        content: TextFormField(
            initialValue: old,
            autofocus: true,
            maxLength: 32,
            decoration: InputDecoration(labelText: 'Preset name', errorText: error),
            onChanged: (v) => name = v,
            onFieldSubmitted: (_) => submit()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: submit, child: const Text('Save'))
        ],
      );
    }));
    if (result == null) return;
    await save({for (final e in _presets.value.entries) (e.key == old ? result : e.key): e.value, if (old == null) result: encoded});
  }

  Future<void> manage(BuildContext context, Offset p, String name) async {
    final box = Overlay.of(context).context.findRenderObject() as RenderBox;
    final action = await showMenu<String>(context: context, position: RelativeRect.fromSize(box.globalToLocal(p) & Size.zero, box.size), items: [
      for (final a in ['Edit filters', 'Rename', 'Delete']) PopupMenuItem(value: a, child: Text(a))
    ]);
    if (action == 'Rename') return namePreset(old: name);
    if (action == 'Edit filters') {
      final result = await Get.dialog<Map>(
          EHSearchConfigDialog(type: EHSearchConfigDialogType.filter, searchConfig: SearchConfig.fromJson(jsonDecode(_presets.value[name]!))));
      if (result != null) {
        final c = result['searchConfig'] as SearchConfig;
        await save({..._presets.value, name: jsonEncode(c)});
        await apply(c);
      }
    }
    if (action == 'Delete') {
      final ok = await Get.dialog<bool>(Builder(
          builder: (context) => AlertDialog(title: Text('Delete “$name”?'), actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete'))
              ])));
      if (ok == true) await save({..._presets.value}..remove(name));
    }
  }

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(
            child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: ValueListenableBuilder<Map<String, String>>(
                    valueListenable: _presets,
                    builder: (context, data, _) {
                      final current = signature(logic.state.searchConfig);
                      final items = {'All': SearchConfig(), for (final e in data.entries) e.key: SearchConfig.fromJson(jsonDecode(e.value))};
                      return Row(mainAxisSize: MainAxisSize.min, children: [
                        for (final e in items.entries)
                          Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 3),
                              child: GestureDetector(
                                  onSecondaryTapUp: e.key == 'All' ? null : (d) => manage(context, d.globalPosition, e.key),
                                  child: Tooltip(
                                      message: e.key == 'All' ? 'Clear filters' : 'Right-click to edit, rename or delete',
                                      child: ChoiceChip(
                                          showCheckmark: false,
                                          label: Text(e.key),
                                          selected: current == signature(e.value),
                                          onSelected: (_) => apply(e.value)))))
                      ]);
                    }))),
        IconButton(tooltip: 'Save current filters', onPressed: () => namePreset(), icon: const Icon(Icons.add)),
        IconButton(tooltip: 'filter'.tr, icon: const Icon(Icons.filter_alt_outlined, size: 28), onPressed: logic.handleTapFilterButton),
        const SizedBox(width: 14),
        ValueListenableBuilder<bool>(
            valueListenable: dimRead,
            builder: (_, v, child) => IconButton(
                tooltip: v ? 'Stop dimming read galleries' : 'Dim read galleries',
                icon: Icon(v ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () {
                  dimRead.value = !v;
                  storageService.write('desktop.dimVisited', !v);
                })),
      ]);
}
