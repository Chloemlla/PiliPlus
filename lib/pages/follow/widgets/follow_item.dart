import 'package:pili_plus/common/widgets/pendant_avatar.dart';
import 'package:pili_plus/models_new/follow/list.dart';
import 'package:pili_plus/pages/share/view.dart' show UserModel;
import 'package:pili_plus/utils/feed_back.dart';
import 'package:pili_plus/utils/global_data.dart';
import 'package:pili_plus/utils/request_utils.dart';
import 'package:pili_plus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:flutter/material.dart';

/// 关注列表长按/右键编辑备注。
Future<void> showFollowItemRemarkDialog(
  BuildContext context,
  FollowItemModel item,
) async {
  final controller = TextEditingController(
    text: GlobalData().remarkMids[item.mid] ?? '',
  );
  final result = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('设置备注'),
      content: TextField(
        controller: controller,
        autofocus: true,
        minLines: 1,
        maxLines: 3,
        decoration: const InputDecoration(hintText: '留空则删除备注'),
      ),
      actions: [
        TextButton(onPressed: Get.back, child: const Text('取消')),
        TextButton(
          onPressed: () => Get.back(result: controller.text),
          child: const Text('确定'),
        ),
      ],
    ),
  );
  controller.dispose();
  if (result == null) return;
  final map = Map<int, String>.from(GlobalData().remarkMids);
  final remark = result.trim();
  if (remark.isEmpty) {
    map.remove(item.mid);
  } else {
    map[item.mid] = remark;
  }
  Pref.remarkMids = map;
  GlobalData().remarkMids = map;
  GlobalData().remarkVersion.value++;
}

class FollowItem extends StatelessWidget {
  final FollowItemModel item;
  final bool isOwner;
  final ValueChanged? afterMod;
  final ValueChanged<UserModel>? onSelect;

  const FollowItem({
    super.key,
    required this.item,
    this.afterMod,
    bool? isOwner,
    this.onSelect,
  }) : isOwner = isOwner ?? false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    Widget? followBtn;
    if (isOwner) {
      final isFollow = item.attribute != -1;
      followBtn = FilledButton.tonal(
        onPressed: () => RequestUtils.actionRelationMod(
          context: context,
          mid: item.mid,
          isFollow: isFollow,
          afterMod: afterMod,
        ),
        style: FilledButton.styleFrom(
          visualDensity: .compact,
          tapTargetSize: .shrinkWrap,
          padding: const .symmetric(horizontal: 15),
          foregroundColor: isFollow ? colorScheme.outline : null,
          backgroundColor: isFollow ? colorScheme.onInverseSurface : null,
        ),
        child: Text(
          '${isFollow ? '已' : ''}关注',
          style: const TextStyle(fontSize: 12),
        ),
      );
    }
    return Material(
      type: .transparency,
      child: InkWell(
        onLongPress: () => showFollowItemRemarkDialog(context, item),
        onSecondaryTap: () => showFollowItemRemarkDialog(context, item),
        onTap: () {
          if (onSelect != null) {
            onSelect!.call(
              UserModel(
                mid: item.mid,
                name: item.uname!,
                avatar: item.face!,
                selected: true,
              ),
            );
          } else {
            feedBack();
            Get.toNamed('/member?mid=${item.mid}');
          }
        },
        child: Padding(
          padding: const .symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              PendantAvatar(
                size: 45,
                badgeSize: 14,
                item.face,
                officialType: item.officialVerify?.type,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  spacing: 3,
                  crossAxisAlignment: .start,
                  children: [
                    Text(
                      remarkedName(item.mid, item.uname),
                      maxLines: 1,
                      overflow: .ellipsis,
                      style: const TextStyle(fontSize: 14),
                    ),
                    if (remarkOf(item.mid) case final remark?
                        when remark != item.uname)
                      Text(
                        remark,
                        maxLines: 1,
                        overflow: .ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.outline,
                        ),
                      ),
                    if (item.sign != null)
                      Text(
                        item.sign!,
                        maxLines: 1,
                        overflow: .ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: colorScheme.outline,
                        ),
                      ),
                  ],
                ),
              ),
              ?followBtn,
            ],
          ),
        ),
      ),
    );
  }
}
