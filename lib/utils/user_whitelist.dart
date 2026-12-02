import 'package:pili_plus/utils/global_data.dart';
import 'package:pili_plus/utils/storage_pref.dart';

/// 共享白名单：推荐 / 动态 / 评论三处过滤共用一份名单。
/// 白名单优先于黑名单与各过滤器的屏蔽规则。
abstract final class UserWhitelist {
  static bool contains(int? mid) {
    return mid != null && GlobalData().whitelistMids.containsKey(mid);
  }

  static void save(Map<int, String> whitelistMids) {
    Pref.whitelistMids = whitelistMids;
    GlobalData().whitelistMids = whitelistMids;
  }

  static void add({required int mid, required String name}) {
    final map = Map<int, String>.from(Pref.whitelistMids);
    final displayName = name.trim().isEmpty ? 'UID:$mid' : name.trim();
    map[mid] = displayName;
    save(map);
  }

  static void remove(int mid) {
    final map = Map<int, String>.from(Pref.whitelistMids);
    if (map.remove(mid) != null) save(map);
  }

  static Map<int, String> get all => Pref.whitelistMids;
}
