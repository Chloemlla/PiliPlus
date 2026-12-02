import 'package:pili_plus/http/loading_state.dart';
import 'package:pili_plus/http/video.dart';
import 'package:pili_plus/models/common/rcmd_source.dart';
import 'package:pili_plus/models/model_rec_video_item.dart';
import 'package:pili_plus/pages/common/common_controller.dart'
    show RefreshImplMixin;
import 'package:pili_plus/pages/common/common_list_controller.dart';
import 'package:pili_plus/utils/extension/scroll_controller_ext.dart';
import 'package:pili_plus/utils/storage_pref.dart';

class RcmdController extends CommonListController with RefreshImplMixin {
  late bool enableSaveLastData = Pref.enableSaveLastData;

  /// 可在设置页切换后立即生效，无需重启
  RcmdSource rcmdSource = Pref.rcmdSource;

  int? lastRefreshAt;
  late bool savedRcmdTip = Pref.savedRcmdTip;

  @override
  bool get isEnd => false;

  @override
  void onInit() {
    super.onInit();
    page = 0;
    queryData();
  }

  @override
  Future<LoadingState> customGetData() {
    return switch (rcmdSource) {
      RcmdSource.app => VideoHttp.rcmdVideoListApp(freshIdx: page),
      // 桌面端：与官方 Windows 客户端一致，每次请求 30 条
      RcmdSource.desktop => VideoHttp.rcmdVideoList(
        freshIdx: page,
        ps: 30,
        desktop: true,
      ),
      RcmdSource.web => VideoHttp.rcmdVideoList(freshIdx: page, ps: 20),
      RcmdSource.mixed => _mergedRcmd(),
    };
  }

  /// App + Web 合并：两路并发取数，按 aid/bvid 去重后交错拼接，
  /// 单路失败时仍展示另一路的结果。
  Future<LoadingState> _mergedRcmd() async {
    final appFuture = VideoHttp.rcmdVideoListApp(freshIdx: page);
    final webFuture = VideoHttp.rcmdVideoList(freshIdx: page, ps: 20);
    final appRes = await appFuture;
    final webRes = await webFuture;

    final lists = <List<BaseRcmdVideoItemModel>>[];
    Error? error;
    switch (appRes) {
      case Success(:final response):
        lists.add(response);
      case Error failure:
        error = failure;
      default:
    }
    switch (webRes) {
      case Success(:final response):
        lists.add(response);
      case Error failure:
        error ??= failure;
      default:
    }
    if (lists.isEmpty) return error ?? const Error('推荐获取失败');
    if (lists.length == 1) return Success(lists.single);

    final seen = <String>{};
    final merged = <BaseRcmdVideoItemModel>[];
    for (var index = 0; lists.any((list) => index < list.length); index++) {
      for (final list in lists) {
        if (index >= list.length) continue;
        final item = list[index];
        final key = item.aid != null ? 'av${item.aid}' : item.bvid;
        if (key == null || seen.add(key)) merged.add(item);
      }
    }
    return Success(merged);
  }

  @override
  bool handleError(String? errMsg) {
    return enableSaveLastData;
  }

  @override
  void handleListResponse(List dataList) {
    if (enableSaveLastData && page == 0) {
      if (loadingState.value case Success(:final response)) {
        if (response != null && response.isNotEmpty) {
          if (savedRcmdTip) {
            lastRefreshAt = dataList.length;
          }
          if (response.length > 200) {
            dataList.addAll(response.take(50));
          } else {
            dataList.addAll(response);
          }
        }
      }
    }
  }

  @override
  Future<void> onRefresh() {
    page = 0;
    isEnd = false;
    return queryData();
  }

  void toTopAndRefresh() {
    scrollController.jumpToTop();
    showRefresh();
  }
}
