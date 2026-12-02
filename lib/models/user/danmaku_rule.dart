import 'package:pili_plus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:pili_plus/models/user/danmaku_block.dart';
import 'package:flutter/foundation.dart' show debugPrint;

class RuleFilter {
  /// 服务端允许 `/pattern/` 与 `/pattern/ims` 两种形态；无分隔时整串即 pattern。
  static final _regExp = RegExp(r'^/(.*)/([imsu]*)$', dotAll: true);

  List<String> dmFilterString = [];
  List<RegExp> dmRegExp = [];

  /// 无法编译的正则原文，保留以便导出/编辑时不丢失用户输入。
  List<String> invalidDmRegExp = [];
  Set<String> dmUid = {};

  int count = 0;

  RuleFilter(this.dmFilterString, this.dmRegExp, this.dmUid, [int? count]) {
    this.count =
        count ?? dmFilterString.length + dmRegExp.length + dmUid.length;
  }

  RuleFilter.fromRuleTypeEntries(List<List<SimpleRule>> rules) {
    dmFilterString = rules[0].map((e) => e.filter).toList();
    dmRegExp = <RegExp>[];
    invalidDmRegExp = <String>[];
    for (final rule in rules[1]) {
      final compiled = compileDanmakuRegExp(rule.filter);
      if (compiled != null) {
        dmRegExp.add(compiled);
      } else {
        invalidDmRegExp.add(rule.filter);
      }
    }
    dmUid = rules[2].map((e) => e.filter).toSet();
    count = dmFilterString.length + dmRegExp.length + dmUid.length;
  }

  RuleFilter.empty();

  /// 编译单条弹幕屏蔽正则。支持 `/pattern/flags`（i/m/s/u）与裸 pattern；
  /// 非法时返回 null，绝不抛出——历史脏数据不能让播放路径崩溃。
  static RegExp? compileDanmakuRegExp(String raw) {
    var pattern = raw;
    var caseSensitive = false;
    var multiLine = false;
    var dotAll = false;
    var unicode = false;
    if (_regExp.firstMatch(raw) case final match?) {
      pattern = match.group(1) ?? '';
      final flags = match.group(2) ?? '';
      caseSensitive = !flags.contains('i');
      multiLine = flags.contains('m');
      dotAll = flags.contains('s');
      unicode = flags.contains('u');
    }
    if (pattern.isEmpty) return null;
    try {
      return RegExp(
        pattern,
        caseSensitive: caseSensitive,
        multiLine: multiLine,
        dotAll: dotAll,
        unicode: unicode,
      );
    } on FormatException catch (e) {
      debugPrint('Invalid danmaku regex ignored: $raw ($e)');
      return null;
    }
  }

  /// 编译一批可空 pattern（反序列化路径用），非法项被跳过。
  static List<RegExp> compileDanmakuRegExps(Iterable<String> patterns) => [
    for (final pattern in patterns)
      if (compileDanmakuRegExp(pattern) case final compiled?) compiled,
  ];

  bool remove(DanmakuElem elem) {
    return dmUid.contains(elem.midHash) ||
        dmFilterString.any((i) => elem.content.contains(i)) ||
        dmRegExp.any((i) => i.hasMatch(elem.content));
  }
}
