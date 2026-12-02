import 'dart:async';

import 'package:pili_plus/common/widgets/dialog/dialog.dart';
import 'package:pili_plus/http/loading_state.dart';
import 'package:pili_plus/http/search.dart';
import 'package:pili_plus/models/search/suggest.dart';
import 'package:pili_plus/models_new/search/search_rcmd/data.dart';
import 'package:pili_plus/models_new/search/search_trending/data.dart';
import 'package:pili_plus/utils/app_scheme.dart';
import 'package:pili_plus/utils/clipboard_video_link_handler.dart';
import 'package:pili_plus/utils/extension/get_ext.dart';
import 'package:pili_plus/utils/extension/string_ext.dart';
import 'package:pili_plus/utils/id_utils.dart';
import 'package:pili_plus/utils/platform_utils.dart';
import 'package:pili_plus/utils/storage.dart';
import 'package:pili_plus/utils/persistence.dart';
import 'package:pili_plus/utils/storage_pref.dart';
import 'package:pili_plus/utils/storage/search_history_store.dart';
import 'package:pili_plus/services/synapse_sync_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';
import 'package:stream_transform/stream_transform.dart';

mixin DebounceStreamMixin<T> {
  final Duration duration = const Duration(milliseconds: 200);
  StreamController<T>? ctr;
  StreamSubscription<T>? _sub;
  void onValueChanged(T value);

  void subInit() {
    _sub = (ctr = StreamController<T>()).stream
        .debounce(duration, trailing: true)
        .listen(onValueChanged);
  }

  void subDispose() {
    _sub?.cancel();
    ctr?.close();
    _sub = null;
    ctr = null;
  }
}
abstract class DebounceStreamState<T extends StatefulWidget, S> extends State<T>
    with DebounceStreamMixin<S> {
  @override
  void dispose() {
    subDispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    subInit();
  }
}

class BaseSearchController extends GetxController {
  static const int maxSearchHistory = 100;

  final historyList = List<String>.from(
    _trimHistory(
      (GStorage.historyWord.get('cacheList') as List?) ??
          SearchHistoryStore.visible().map((entry) => entry.keyword).toList(),
    ),
  ).obs;

  static List<String> _trimHistory(List<dynamic> raw) {
    final list = raw.map((item) => item.toString()).toList();
    if (list.length <= maxSearchHistory) return list;
    return list.sublist(0, maxSearchHistory);
  }

  late final Rx<LoadingState<SearchTrendingData>> trendingState;

  final recordSearchHistory = Pref.recordSearchHistory.obs;
  final searchSuggestion = Pref.searchSuggestion;
  final enableTrending = Pref.enableTrending;
  final enableSearchRcmd = Pref.enableSearchRcmd;

  @override
  void onInit() {
    super.onInit();

    if (enableTrending) {
      trendingState = LoadingState<SearchTrendingData>.loading().obs;
      queryTrendingList();
    }
  }

  // 获取热搜关键词
  Future<void> queryTrendingList() async {
    trendingState.value = await SearchHttp.searchTrending(limit: 10);
  }
}

class SSearchController extends GetxController
    with DebounceStreamMixin<String> {
  SSearchController(this.tag);
  final String tag;

  final searchFocusNode = FocusNode();
  final controller = TextEditingController();
  final _baseCtr = Get.putOrFind(BaseSearchController.new);

  String? hintText;

  int initIndex = 0;

  // uid
  final RxBool showUidBtn = false.obs;

  // history
  RxBool get recordSearchHistory => _baseCtr.recordSearchHistory;
  RxList<String> get historyList => _baseCtr.historyList;

  // suggestion
  bool get searchSuggestion => _baseCtr.searchSuggestion;
  late final RxList<SearchSuggestItem> searchSuggestList;

  // trending
  bool get enableTrending => _baseCtr.enableTrending;
  Rx<LoadingState<SearchTrendingData>> get trendingState =>
      _baseCtr.trendingState;

  // rcmd
  bool get enableSearchRcmd => _baseCtr.enableSearchRcmd;
  late final Rx<LoadingState<SearchRcmdData>> recommendData;

  Future<void> Function() get queryTrendingList => _baseCtr.queryTrendingList;

  @override
  void onInit() {
    super.onInit();
    final params = Get.parameters;
    hintText = params['hintText'];
    final text = params['text'];
    if (text != null) {
      controller.text = text;
    }

    if (searchSuggestion) {
      subInit();
      searchSuggestList = <SearchSuggestItem>[].obs;
      if (text != null) onValueChanged(text);
    }

    if (enableSearchRcmd) {
      recommendData = LoadingState<SearchRcmdData>.loading().obs;
      queryRecommendList();
    }
  }

  void validateUid() {
    showUidBtn.value = IdUtils.digitOnlyRegExp.hasMatch(controller.text);
  }

  void onChange(String value) {
    validateUid();
    if (searchSuggestion) {
      if (value.isEmpty) {
        searchSuggestList.clear();
      } else {
        ctr!.add(value);
      }
    }
  }

  void onClear() {
    if (controller.value.text != '') {
      controller.clear();
      if (searchSuggestion) searchSuggestList.clear();
      searchFocusNode.requestFocus();
      showUidBtn.value = false;
    } else {
      Get.back();
    }
  }

  // 搜索
  Future<void> submit() async {
    if (controller.text.isEmpty) {
      if (hintText.isNullOrEmpty) return;
      controller.text = hintText!;
      validateUid();
    }

    final text = controller.text;

    // 分享文案里夹带的链接（如「【标题】 https://b23.tv/xxxx」）先抽出链接再跳转，
    // 抽不出链接时按普通关键词搜索。
    final sharedLink = ClipboardVideoLinkHandler.extractVideoLink(text);
    if (sharedLink != null &&
        await PiliScheme.routePushFromUrl(sharedLink, selfHandle: true)) {
      return;
    }

    if (await PiliScheme.routePushFromUrl(text, selfHandle: true)) {
      return;
    }

    if (recordSearchHistory.value) {
      historyList
        ..remove(text)
        ..insert(0, text);
      if (historyList.length > BaseSearchController.maxSearchHistory) {
        historyList.removeRange(
          BaseSearchController.maxSearchHistory,
          historyList.length,
        );
      }
      Persistence.background(
        Future.wait([
          GStorage.historyWord.put('cacheList', historyList.toList()),
          SearchHistoryStore.upsert(text),
        ]),
        label: 'search history add',
      );
      SynapseSyncService.scheduleSync();
    }

    searchFocusNode.unfocus();
    Get.toNamed(
      '/searchResult',
      parameters: {'tag': tag, 'keyword': text},
      arguments: {'initIndex': initIndex, 'fromSearch': true},
    )?.then((val) {
      searchFocusNode.requestFocus();
      if (PlatformUtils.isDesktop) {
        SchedulerBinding.instance.addPostFrameCallback((_) {
          controller.selection = TextSelection.collapsed(
            offset: controller.text.length,
          );
        });
      }
      if (val is bool && val) {
        onValueChanged(text);
      }
    });
  }

  Future<void> queryRecommendList() async {
    recommendData.value = await SearchHttp.searchRecommend();
  }

  void onClickKeyword(String keyword, {bool clearSuggest = true}) {
    controller.text = keyword;
    validateUid();

    if (searchSuggestion && clearSuggest) searchSuggestList.clear();
    submit();
  }

  @override
  Future<void> onValueChanged(String value) async {
    final res = await SearchHttp.searchSuggest(term: value);
    if (res case Success(:final response)) {
      if (response.tag?.isNotEmpty == true) {
        searchSuggestList.value = response.tag!;
      }
    }
  }

  void onLongSelect(String word) {
    historyList.remove(word);
    Persistence.background(
      Future.wait([
        GStorage.historyWord.put('cacheList', historyList),
        SearchHistoryStore.tombstone(word),
      ]),
      label: 'search history remove',
    );
    SynapseSyncService.scheduleSync();
  }

  void onClearHistory() {
    showConfirmDialog(
      context: Get.context!,
      title: const Text('确定清空搜索历史？'),
      onConfirm: () {
        historyList.clear();
        Persistence.background(
          Future.wait([
            GStorage.historyWord.delete('cacheList'),
            SearchHistoryStore.tombstoneAll(),
          ]),
          label: 'search history clear',
        );
        SynapseSyncService.scheduleSync();
      },
    );
  }

  @override
  void onClose() {
    subDispose();
    searchFocusNode.dispose();
    controller.dispose();
    super.onClose();
  }
}
