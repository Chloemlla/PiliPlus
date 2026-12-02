import 'package:pili_plus/utils/storage_pref.dart';

class GlobalData {
  int imgQuality = Pref.picQuality;

  num? coins;

  void afterCoin(num coin) {
    if (coins != null) {
      coins = coins! - coin;
    }
  }

  Set<int> blackMids = Pref.blackMids;

  Map<int, String> whitelistMids = Pref.whitelistMids;

  bool dynamicsWaterfallFlow = Pref.dynamicsWaterfallFlow;

  bool showMedal = Pref.showMedal;

  // 私有构造函数
  GlobalData._();

  // 单例实例
  static final GlobalData _instance = GlobalData._();

  // 获取全局实例
  factory GlobalData() => _instance;
}

extension IterableExt<E> on Iterable<E> {
  /// 过滤本地黑名单，但白名单用户始终保留（白名单优先于黑名单）。
  Iterable<E> whereNotBlocked(Object? /* mid */ Function(E element) test) =>
      where((e) {
        final mid = test(e);
        if (mid is int && GlobalData().whitelistMids.containsKey(mid)) {
          return true;
        }
        return !GlobalData().blackMids.contains(mid);
      });
}
