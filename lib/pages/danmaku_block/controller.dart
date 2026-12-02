import 'dart:convert';

import 'package:pili_plus/http/danmaku_block.dart';
import 'package:pili_plus/http/loading_state.dart';
import 'package:pili_plus/models/common/dm_block_type.dart';
import 'package:pili_plus/models/user/danmaku_block.dart';
import 'package:pili_plus/models/user/danmaku_rule.dart';
import 'package:pili_plus/plugin/pl_player/controller.dart';
import 'package:pili_plus/utils/storage_pref.dart';
import 'package:archive/archive.dart' show getCrc32;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:flutter/material.dart';

class DanmakuBlockController extends GetxController
    with GetSingleTickerProviderStateMixin {
  late final List<RxList<SimpleRule>> rules = List.generate(
    DmBlockType.values.length,
    (_) => <SimpleRule>[].obs,
  );

  /// 是否已从服务端成功拉到规则；拉取失败时不能拿空列表覆盖本地缓存。
  bool loaded = false;

  late TabController tabController;

  @override
  void onInit() {
    super.onInit();
    queryDanmakuFilter();
    tabController = TabController(length: 3, vsync: this);
  }

  @override
  void onClose() {
    tabController.dispose();
    super.onClose();
  }

  Future<void> queryDanmakuFilter() async {
    SmartDialog.showLoading(msg: '正在同步弹幕屏蔽规则……');
    final result = await DanmakuFilterHttp.danmakuFilter();
    SmartDialog.dismiss();
    if (result case Success(:final response)) {
      rules[0].addAll(response.rule);
      rules[1].addAll(response.rule1);
      rules[2].addAll(response.rule2);
      loaded = true;
      persistToLocal();
      if (response.toast case final toast?) {
        SmartDialog.showToast(toast);
      }
    } else {
      result.toast();
    }
  }

  /// 把当前规则写入本地缓存并更新播放器使用的过滤器。
  /// 增删成功后立即调用，避免只依赖页面 dispose 落盘。
  void persistToLocal() {
    final ruleFilter = RuleFilter.fromRuleTypeEntries(rules);
    if (PlPlayerController.instance case final player?) {
      player.filters = ruleFilter;
    }
    Pref.danmakuFilterRule = ruleFilter;
  }

  Future<void> danmakuFilterDel(int tabIndex, int itemIndex, int id) async {
    SmartDialog.showLoading(msg: '正在删除弹幕屏蔽规则……');
    final res = await DanmakuFilterHttp.danmakuFilterDel(ids: id);
    SmartDialog.dismiss();
    if (res.isSuccess) {
      rules[tabIndex].removeAt(itemIndex);
      persistToLocal();
      SmartDialog.showToast('删除成功');
    } else {
      res.toast();
    }
  }

  Future<void> danmakuFilterAdd({
    required String filter,
    required int type,
  }) async {
    if (type == 2) {
      filter = getCrc32(ascii.encode(filter), 0).toRadixString(16);
    }
    SmartDialog.showLoading(msg: '正在添加弹幕屏蔽规则……');
    final res = await DanmakuFilterHttp.danmakuFilterAdd(
      filter: filter,
      type: type,
    );
    SmartDialog.dismiss();
    if (res case Success(:final response)) {
      rules[type].add(response);
      persistToLocal();
      SmartDialog.showToast('添加成功');
    } else {
      res.toast();
    }
  }

  /// 导出为可读 JSON：每条规则带类型，正则保留服务端原始形态（含 flags）。
  List<Map<String, dynamic>> exportRules() => [
    for (var type = 0; type < rules.length; type++)
      for (final rule in rules[type]) {'type': type, 'filter': rule.filter},
  ];

  /// 按「服务端为准」同步导入：新增缺失项、删除多余项，逐条调用接口。
  Future<void> importDanmakuFilter(dynamic json) async {
    if (json is! List) {
      SmartDialog.showToast('导入内容格式不正确');
      return;
    }
    final incoming = <(int, String)>[];
    for (final item in json) {
      if (item is! Map) continue;
      final type = item['type'];
      final filter = item['filter'];
      if (type is! num || filter is! String || filter.isEmpty) continue;
      final index = type.toInt();
      if (index < 0 || index >= rules.length) continue;
      incoming.add((index, filter));
    }
    if (incoming.isEmpty) {
      SmartDialog.showToast('导入内容中没有有效规则');
      return;
    }

    final incomingSet = incoming.toSet();
    final existingMap = <(int, String), int>{};
    for (var type = 0; type < rules.length; type++) {
      for (final rule in rules[type]) {
        existingMap[(type, rule.filter)] = rule.id;
      }
    }
    final toDelete = existingMap.entries
        .where((entry) => !incomingSet.contains(entry.key))
        .toList();
    final toAdd = incoming
        .where((entry) => !existingMap.containsKey(entry))
        .toList();
    if (toDelete.isEmpty && toAdd.isEmpty) {
      SmartDialog.showToast('规则已是最新，无需同步');
      return;
    }

    SmartDialog.showLoading(msg: '正在同步弹幕屏蔽规则……');
    var deleted = 0;
    var added = 0;
    for (final entry in toDelete) {
      final (type, filter) = entry.key;
      final res = await DanmakuFilterHttp.danmakuFilterDel(ids: entry.value);
      if (res.isSuccess) {
        deleted++;
        rules[type].removeWhere((e) => e.id == entry.value);
      }
    }
    for (final (type, filter) in toAdd) {
      final res = await DanmakuFilterHttp.danmakuFilterAdd(
        filter: filter,
        type: type,
      );
      if (res case Success(:final response)) {
        rules[type].add(response);
        added++;
      }
    }
    SmartDialog.dismiss();
    persistToLocal();
    SmartDialog.showToast('同步完成：新增 $added 条，删除 $deleted 条');
  }
}
