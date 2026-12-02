import 'package:get/get_rx/src/rx_types/rx_types.dart' show RxInt;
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

  Map<int, String> remarkMids = Pref.remarkMids;

  bool remarkReplaceName = Pref.remarkReplaceName;

  /// 备注变化的订阅点：Obx 读取它即可在备注修改后重建。
  final RxInt remarkVersion = RxInt(0);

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

/// 取备注原文（含换行），无备注返回 null。
/// 不受替换开关影响——追加位与备注行都用它。
String? remarkOf(int? mid) {
  // 订阅点：备注改动后依赖它的界面会重建
  GlobalData().remarkVersion.value;
  if (mid == null) return null;
  final remark = GlobalData().remarkMids[mid];
  return (remark == null || remark.isEmpty) ? null : remark;
}

/// 名字位的统一入口：返回应当显示在名字位上的文本。
/// 未开启替换 / mid 为空 / 无备注 → 原样返回 rawName；
/// 开启替换且有备注 → 返回备注首行。
String remarkedName(int? mid, String? rawName) {
  final name = rawName ?? '';
  if (!GlobalData().remarkReplaceName) return name;
  final remark = remarkOf(mid);
  if (remark == null) return name;
  final firstLine = remark.split('\n').first.trim();
  return firstLine.isEmpty ? name : firstLine;
}
