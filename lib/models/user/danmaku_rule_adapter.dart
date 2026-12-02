import 'package:pili_plus/models/user/danmaku_rule.dart';
import 'package:hive_ce/hive.dart';

class RuleFilterAdapter extends TypeAdapter<RuleFilter> {
  @override
  final int typeId = 12;

  @override
  RuleFilter read(BinaryReader reader) {
    final dmFilterString = reader.readStringList();
    // 历史数据里可能混有非法正则：逐条编译，非法项单独留存，不抛异常
    final patterns = reader.readStringList();
    final dmRegExp = <RegExp>[];
    final invalid = <String>[];
    for (final pattern in patterns) {
      if (RuleFilter.compileDanmakuRegExp(pattern) case final compiled?) {
        dmRegExp.add(compiled);
      } else {
        invalid.add(pattern);
      }
    }
    final filter = RuleFilter(
      dmFilterString,
      dmRegExp,
      reader.readStringList().toSet(),
    )..invalidDmRegExp = invalid;
    return filter;
  }

  @override
  void write(BinaryWriter writer, RuleFilter obj) {
    writer
      ..writeStringList(obj.dmFilterString)
      ..writeStringList([
        ...obj.dmRegExp.map((i) => i.pattern),
        ...obj.invalidDmRegExp,
      ])
      ..writeStringList(obj.dmUid.toList());
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RuleFilterAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
