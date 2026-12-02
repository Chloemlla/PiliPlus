import 'package:pili_plus/common/style.dart';
import 'package:pili_plus/models/common/enum_with_label.dart';
import 'package:pili_plus/pages/setting/widgets/list_editor_dialog.dart';
import 'package:pili_plus/pages/setting/widgets/normal_item.dart';
import 'package:pili_plus/pages/setting/widgets/popup_item.dart';
import 'package:pili_plus/pages/setting/widgets/select_dialog.dart';
import 'package:pili_plus/pages/setting/widgets/switch_item.dart';
import 'package:pili_plus/utils/storage.dart';
import 'package:pili_plus/utils/storage_pref.dart';
import 'package:flutter/material.dart' hide PopupMenuItemSelected;
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

@immutable
sealed class SettingsModel {
  final String? subtitle;
  final Widget? leading;
  final EdgeInsetsGeometry? contentPadding;
  final TextStyle? titleStyle;

  String? get title;
  Widget get widget;
  String get effectiveTitle;
  String? get effectiveSubtitle;

  /// Stable id for settings search locate (unique within a category page).
  String get settingsId => effectiveTitle;

  const SettingsModel({
    this.subtitle,
    this.leading,
    this.contentPadding,
    this.titleStyle,
  });
}

class SplitModel extends SettingsModel {
  const SplitModel({
    super.contentPadding,
    super.titleStyle,
    required this.normalModel,
    required this.switchModel,
  });

  @override
  String? get effectiveSubtitle => normalModel.effectiveSubtitle;

  @override
  String get effectiveTitle => normalModel.effectiveTitle;

  @override
  String? get title => normalModel.title;

  final NormalModel normalModel;

  final SwitchModel switchModel;

  @override
  String get settingsId => switchModel.setKey;

  @override
  Widget get widget => SetSwitchItem(
    title: effectiveTitle,
    subtitle: effectiveSubtitle,
    setKey: switchModel.setKey,
    defaultVal: switchModel.defaultVal,
    onChanged: switchModel.onChanged,
    needReboot: switchModel.needReboot,
    leading: normalModel.leading,
    onTap: switchModel.onTap,
    contentPadding: contentPadding,
    titleStyle: titleStyle,
    isSplit: true,
  );
}

class PopupModel<T extends EnumWithLabel> extends SettingsModel {
  const PopupModel({
    required this.title,
    super.leading,
    super.contentPadding,
    super.titleStyle,
    required this.value,
    required this.items,
    required this.onSelected,
  });

  @override
  String? get effectiveSubtitle => null;

  @override
  String get effectiveTitle => title;

  @override
  final String title;

  final ValueGetter<T> value;
  final Iterable<T> items;
  final PopupMenuItemSelected<T> onSelected;

  @override
  String get settingsId => 'popup:$title';

  @override
  Widget get widget => PopupListTile<T>(
    safeArea: false,
    leading: leading,
    title: Text(title),
    value: () {
      final v = value();
      return (v, v.label);
    },
    itemBuilder: (_) => enumItemBuilder(items),
    onSelected: onSelected,
  );
}

class NormalModel extends SettingsModel {
  @override
  final String? title;
  final ValueGetter<String>? getTitle;
  final ValueGetter<String>? getSubtitle;
  final Widget Function(ThemeData theme)? getTrailing;
  final void Function(BuildContext context, VoidCallback setState)? onTap;

  const NormalModel({
    super.subtitle,
    super.leading,
    super.contentPadding,
    super.titleStyle,
    this.title,
    this.getTitle,
    this.getSubtitle,
    this.getTrailing,
    this.onTap,
  }) : assert(title != null || getTitle != null);

  const NormalModel.split({
    super.subtitle,
    super.leading,
    super.contentPadding,
    super.titleStyle,
    this.title,
    this.getTitle,
    this.getSubtitle,
    this.getTrailing,
  }) : onTap = null,
       assert(title != null || getTitle != null);

  @override
  String get effectiveTitle => title ?? getTitle!();
  @override
  String? get effectiveSubtitle => subtitle ?? getSubtitle?.call();

  @override
  String get settingsId => title ?? 'normal:${getTitle!()}';

  @override
  Widget get widget => NormalItem(
    title: title,
    getTitle: getTitle,
    subtitle: subtitle,
    getSubtitle: getSubtitle,
    leading: leading,
    getTrailing: getTrailing,
    onTap: onTap,
    contentPadding: contentPadding,
    titleStyle: titleStyle,
  );
}

class SwitchModel extends SettingsModel {
  @override
  final String? title;
  final String setKey;
  final bool defaultVal;
  final ValueChanged<bool>? onChanged;
  final bool needReboot;
  final void Function(BuildContext context)? onTap;

  const SwitchModel({
    super.subtitle,
    super.leading,
    super.contentPadding,
    super.titleStyle,
    required String this.title,
    required this.setKey,
    this.defaultVal = false,
    this.onChanged,
    this.needReboot = false,
    this.onTap,
  });

  const SwitchModel.split({
    required this.setKey,
    this.defaultVal = false,
    this.needReboot = false,
    this.onChanged,
    this.onTap,
  }) : title = null;

  @override
  String get effectiveTitle => title!;
  @override
  String? get effectiveSubtitle => subtitle;

  @override
  String get settingsId => setKey;

  @override
  Widget get widget => SetSwitchItem(
    title: title!,
    subtitle: subtitle,
    setKey: setKey,
    defaultVal: defaultVal,
    onChanged: onChanged,
    needReboot: needReboot,
    leading: leading,
    onTap: onTap,
    contentPadding: contentPadding,
    titleStyle: titleStyle,
  );
}

SettingsModel getBanWordModel({
  required String title,
  required String key,
  required ValueChanged<RegExp> onChanged,
  String? banScope,
}) {
  String banWord = GStorage.setting.get(key, defaultValue: '');
  return NormalModel(
    leading: const Icon(Icons.filter_alt_outlined),
    title: title,
    getSubtitle: () {
      final subtitle = banWord.isEmpty ? "点击添加" : banWord;
      if (banScope != null) {
        return '作用域: $banScope\n$subtitle';
      }
      return subtitle;
    },
    onTap: (context, setState) {
      String editValue = banWord;
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          constraints: Style.dialogFixedConstraints,
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('使用|隔开，如：尝试|测试'),
              TextFormField(
                autofocus: true,
                initialValue: editValue,
                textInputAction: TextInputAction.newline,
                minLines: 1,
                maxLines: 4,
                onChanged: (value) => editValue = value,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: Text(
                '取消',
                style: TextStyle(color: ColorScheme.of(context).outline),
              ),
            ),
            TextButton(
              child: const Text('保存'),
              onPressed: () {
                Get.back();
                banWord = editValue;
                setState();
                onChanged(RegExp(banWord, caseSensitive: false));
                SmartDialog.showToast('已保存');
                GStorage.setting.put(key, banWord);
              },
            ),
          ],
        ),
      );
    },
  );
}

/// 列表式关键词编辑：逐项独立编译为正则，单项非法只跳过该项。
/// 存储仍为单个字符串（旧值用 `|`、新值用换行），见 `Pref.parseBanWordItems`。
SettingsModel getListBanWordModel({
  required String title,
  required String key,
  required ValueChanged<List<RegExp>> onChanged,
  String? banScope,
}) {
  String banWord = GStorage.setting.get(key, defaultValue: '');
  return NormalModel(
    leading: const Icon(Icons.filter_alt_outlined),
    title: title,
    getSubtitle: () {
      final items = Pref.parseBanWordItems(banWord);
      final subtitle = items.isEmpty ? '点击添加' : '${items.length} 个关键词';
      if (banScope != null) {
        return '作用域: $banScope\n$subtitle';
      }
      return subtitle;
    },
    onTap: (context, setState) async {
      final result = await showDialog<List<String>>(
        context: context,
        builder: (context) => ListEditorDialog(
          title: title,
          initialItems: Pref.parseBanWordItems(banWord),
          hintText: '输入关键词或正则表达式',
          itemLabel: '关键词',
          // 每项都是独立正则，非法项在编译时会被跳过，在源头拦下
          validator: (value) =>
              Pref.isBanWordPatternValid(value) ? null : '无效的正则表达式',
          // 已存的历史项不经过 validator，打开时逐项标记
          patternValidator: Pref.isBanWordPatternValid,
        ),
      );
      if (result != null) {
        banWord = result.join('\n');
        setState();
        onChanged(Pref.compileBanWord(banWord));
        SmartDialog.showToast('已保存');
        Pref.setSetting(key, banWord);
      }
    },
  );
}

/// 纯文本列表编辑（不做正则校验），用于按字面包含匹配的关键词，
/// 例如搜索结果本地过滤。存储为换行分隔的字符串。
SettingsModel getListTextModel({
  required String title,
  required String key,
  ValueChanged<List<String>>? onChanged,
  String? banScope,
}) {
  String stored = GStorage.setting.get(key, defaultValue: '');
  List<String> parse(String raw) => raw
      .split('\n')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  return NormalModel(
    leading: const Icon(Icons.filter_alt_outlined),
    title: title,
    getSubtitle: () {
      final count = parse(stored).length;
      final subtitle = count == 0 ? '点击添加' : '$count 个关键词';
      if (banScope == null) return subtitle;
      return '作用域: $banScope\n$subtitle';
    },
    onTap: (context, setState) async {
      final result = await showDialog<List<String>>(
        context: context,
        builder: (context) => ListEditorDialog(
          title: title,
          initialItems: parse(stored),
          hintText: '输入关键词（按字面包含匹配）',
          itemLabel: '关键词',
        ),
      );
      if (result == null) return;
      stored = result.join('\n');
      setState();
      onChanged?.call(result);
      SmartDialog.showToast('已保存');
      Pref.setSetting(key, stored);
    },
  );
}

/// 带昵称的 UID 列表编辑：显示为「昵称 (UID)」，新增项只输 UID。
SettingsModel getListUidWithNameModel({
  required String title,
  required Map<int, String> Function() getUidsMap,
  required void Function(Map<int, String>) setUidsMap,
  required void Function() onUpdate,
  Widget? leading,
  String emptySubtitle = '点击添加',
  String Function(int count)? countSubtitleBuilder,
}) {
  return NormalModel(
    leading: leading ?? const Icon(Icons.person_off_outlined),
    title: title,
    getSubtitle: () {
      final uidsMap = getUidsMap();
      if (uidsMap.isEmpty) return emptySubtitle;
      return countSubtitleBuilder?.call(uidsMap.length) ??
          '已加入 ${uidsMap.length} 个用户';
    },
    onTap: (context, setState) async {
      final uidsMap = getUidsMap();
      final items = uidsMap.entries
          .map((e) => '${e.value} (${e.key})')
          .toList();
      final result = await showDialog<List<String>>(
        context: context,
        builder: (context) => ListEditorDialog(
          title: title,
          initialItems: items,
          hintText: '输入用户UID',
          itemLabel: 'UID',
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          allowEdit: false,
          validator: (value) {
            final uid = int.tryParse(value);
            if (uid == null) return 'UID必须是数字';
            if (uid <= 0) return 'UID必须大于0';
            return null;
          },
        ),
      );
      if (result == null) return;
      final newMap = <int, String>{};
      for (final item in result) {
        final match = RegExp(r'(.+?)\s*\((\d+)\)$').firstMatch(item);
        if (match != null) {
          final name = match.group(1)?.trim() ?? '';
          final uid = int.tryParse(match.group(2) ?? '');
          if (uid != null && uid > 0) {
            newMap[uid] = name.isEmpty ? 'UID:$uid' : name;
          }
        } else {
          final uid = int.tryParse(item);
          if (uid != null && uid > 0) {
            newMap[uid] = 'UID:$uid';
          }
        }
      }
      setUidsMap(newMap);
      onUpdate();
      setState();
      SmartDialog.showToast('已保存');
    },
  );
}

SettingsModel getVideoFilterSelectModel({
  required String title,
  String? subtitle,
  String? suffix,
  required String key,
  required List<int> values,
  int defaultValue = 0,
  bool isFilter = true,
  String? filterScope,
  ValueChanged<int>? onChanged,
}) {
  assert(!isFilter || onChanged != null);
  int value = GStorage.setting.get(key, defaultValue: defaultValue);
  return NormalModel(
    title: '$title${isFilter ? '过滤' : ''}',
    leading: const Icon(Icons.timelapse_outlined),
    subtitle: subtitle,
    getSubtitle: subtitle == null
        ? () {
            if (isFilter) {
              final subtitle = '过滤掉$title小于「$value${suffix ?? ""}」的视频';
              if (filterScope != null) {
                return '作用域: $filterScope\n$subtitle';
              }
              return subtitle;
            }
            return '当前$title:「$value${suffix ?? ""}」';
          }
        : null,
    onTap: (context, setState) async {
      var result = await showDialog<int>(
        context: context,
        builder: (context) => SelectDialog<int>(
          title: '选择$title${isFilter ? '（0即不过滤）' : ''}',
          value: value,
          values:
              (values
                    ..addIf(!values.contains(value), value)
                    ..sort())
                  .map((e) => (e, suffix == null ? e.toString() : '$e $suffix'))
                  .toList()
                ..add((-1, '自定义')),
        ),
      );
      if (result != null) {
        if (result == -1 && context.mounted) {
          String valueStr = '';
          await showDialog(
            context: context,
            builder: (context) => AlertDialog(
              title: Text('自定义$title'),
              content: TextField(
                autofocus: true,
                onChanged: (value) => valueStr = value,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(suffixText: suffix),
              ),
              actions: [
                TextButton(
                  onPressed: Get.back,
                  child: Text(
                    '取消',
                    style: TextStyle(color: ColorScheme.of(context).outline),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    try {
                      result = int.parse(valueStr);
                      Get.back();
                    } catch (e) {
                      SmartDialog.showToast(e.toString());
                    }
                  },
                  child: const Text('确定'),
                ),
              ],
            ),
          );
        }
        if (result != -1) {
          value = result!;
          setState();
          onChanged?.call(value);
          GStorage.setting.put(key, value);
        }
      }
    },
  );
}
