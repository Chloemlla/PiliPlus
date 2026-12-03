import 'package:pili_plus/models/common/enum_with_label.dart';

/// 醒目留言（SC）卡片上时间信息的展示方式。
enum SuperChatTimeType implements EnumWithLabel {
  whenPersist('常驻时显示发送时间'),
  always('始终显示发送时间'),
  never('不显示发送时间'),
  ;

  @override
  final String label;

  const SuperChatTimeType(this.label);

  bool showFor({required bool persists}) => switch (this) {
    whenPersist => persists,
    always => true,
    never => false,
  };
}
