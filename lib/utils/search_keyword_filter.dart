import 'package:pili_plus/utils/storage_pref.dart';

/// 搜索结果本地关键词过滤：包含词（满足其一）与排除词（命中即隐藏）。
/// 只影响展示，不改变请求参数与分页。
abstract final class SearchKeywordFilter {
  static List<String> get includes => Pref.searchFilterInclude;
  static List<String> get excludes => Pref.searchFilterExclude;

  static bool get isActive => includes.isNotEmpty || excludes.isNotEmpty;

  static bool accept(String? text) {
    if (!isActive) return true;
    if (text == null) return true;
    final lower = text.toLowerCase();
    for (final word in excludes) {
      if (lower.contains(word)) return false;
    }
    final includeWords = includes;
    if (includeWords.isEmpty) return true;
    for (final word in includeWords) {
      if (lower.contains(word)) return true;
    }
    return false;
  }

  static List<T> filter<T>(List<T> list, String? Function(T item) text) {
    if (!isActive) return list;
    return list.where((item) => accept(text(item))).toList();
  }
}
