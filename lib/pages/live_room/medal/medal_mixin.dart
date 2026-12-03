import 'package:pili_plus/http/loading_state.dart';
import 'package:pili_plus/models_new/live/live_fans_medal/item.dart';
import 'package:pili_plus/pages/common/publish/publish_route.dart';
import 'package:pili_plus/pages/fans_medal/controller.dart';
import 'package:pili_plus/pages/fans_medal/medal_setting_mixin.dart';
import 'package:pili_plus/pages/fans_medal/view.dart';
import 'package:pili_plus/pages/live_room/controller.dart';
import 'package:pili_plus/pages/member/widget/medal_widget.dart';
import 'package:pili_plus/utils/theme_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:flutter/material.dart';

mixin LiveMedalMixin<T extends StatefulWidget>
    on State<T>, MedalSettingMixin<T> {
  ColorScheme get colorScheme;
  LiveRoomController get liveController;

  Widget? get medalBtn {
    if (liveController.isMainLogin) return Obx(buildMedalBtn);
    return null;
  }

  Widget buildMedalBtn() {
    final medal = liveController.medal.value;
    if (medal != null) {
      return GestureDetector(
        behavior: .translucent,
        onTap: showMedalDialog,
        child: Padding(
          padding: const .symmetric(vertical: 5),
          child: MedalWidget.fromMedalInfo(
            medal: medal,
            padding: MedalWidget.mediumPadding,
          ),
        ),
      );
    } else if (liveController.hasMedal) {
      return GestureDetector(
        behavior: .translucent,
        onTap: showMedalDialog,
        child: Container(
          margin: const .symmetric(vertical: 5),
          padding: const .symmetric(horizontal: 4, vertical: 3),
          decoration: BoxDecoration(
            border: .all(color: Colors.white70),
            borderRadius: const .all(.circular(4)),
          ),
          child: const Text(
            '未佩戴',
            style: TextStyle(color: Colors.white70, fontSize: 12, height: 1),
            strutStyle: StrutStyle(fontSize: 12, height: 1, leading: 0),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Future<void> showMedalDialog({bool refresh = true}) async {
    liveController.getUserMedal();
    final medalController = liveController.medalController;
    await medalController.onRefresh();
    if (!mounted) return;
    if (medalController.loadingState.value case Success(:final response)) {
      if (response == null || response.isEmpty) return;
    } else {
      return;
    }
    await showModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      clipBehavior: .hardEdge,
      constraints: const BoxConstraints(maxWidth: 450),
      builder: (_) => Theme(
        data: ThemeUtils.darkTheme,
        child: FractionallySizedBox(
          widthFactor: 1,
          heightFactor: 0.7,
          child: LiveMedalSheet(
            controller: liveController,
            medalController: medalController,
            colorScheme: colorScheme,
            onShowSettings: () {
              Get.back();
              showMedalSettingDialog();
            },
          ),
        ),
      ),
    );
  }
}

/// 直播间粉丝勋章底部面板：MD3 圆角、可拖拽、触底自动分页。
class LiveMedalSheet extends StatefulWidget {
  const LiveMedalSheet({
    super.key,
    required this.controller,
    required this.medalController,
    required this.colorScheme,
    required this.onShowSettings,
  });

  final LiveRoomController controller;
  final FansMedalController medalController;
  final ColorScheme colorScheme;
  final VoidCallback onShowSettings;

  @override
  State<LiveMedalSheet> createState() => _LiveMedalSheetState();
}

class _LiveMedalSheetState extends State<LiveMedalSheet> {
  late final ScrollController _scrollController = ScrollController()
    ..addListener(_onScroll);
  bool _loadingMore = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_loadingMore || !_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels < position.maxScrollExtent - 200) return;
    final medalController = widget.medalController;
    if (medalController.isEnd) return;
    _loadingMore = true;
    medalController.onLoadMore().whenComplete(() {
      if (mounted) setState(() => _loadingMore = false);
    });
  }

  Future<void> _onTapMedal(FansMedalItem item) async {
    final medalController = widget.medalController;
    final isWearing = item.medal.wearingStatus == 1;
    final updated = isWearing
        ? await medalController.onTakeOff(item, refresh: false)
        : await medalController.onWear(item, refresh: false);
    if (!mounted) return;
    if (updated) {
      setState(() {});
      final res = await widget.controller.getUserMedal();
      if (!isWearing && res && mounted) {
        final medal = widget.controller.medal.value;
        if (medal != null && medal.id != item.uinfoMedal.id) {
          SmartDialog.showToast('该直播间不支持展示其他粉丝牌');
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = widget.colorScheme;
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .stretch,
      children: [
        Padding(
          padding: const .fromLTRB(20, 10, 20, 6),
          child: Row(
            children: [
              Text(
                '我的粉丝勋章',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: .w600,
                  color: colorScheme.onSurface,
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: Get.back,
                icon: const Icon(Icons.close, size: 20),
                visualDensity: .compact,
              ),
            ],
          ),
        ),
        Expanded(
          child: Obx(() {
            final list = widget.medalController.loadingState.value.data;
            if (list == null || list.isEmpty) {
              return const Center(child: Text('还没有粉丝勋章'));
            }
            return ListView.builder(
              controller: _scrollController,
              padding: const .only(bottom: 8),
              itemCount: list.length + 1,
              itemBuilder: (context, index) {
                if (index == list.length) {
                  if (!widget.medalController.isEnd) {
                    return const Padding(
                      padding: .symmetric(vertical: 12),
                      child: Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    );
                  }
                  return const SizedBox.shrink();
                }
                final item = list[index];
                return ListTile(
                  dense: true,
                  leading: Radio<bool>(
                    value: item.medal.wearingStatus == 1,
                    // ignore: deprecated_member_use
                    groupValue: true,
                    // ignore: deprecated_member_use
                    onChanged: (_) {},
                    visualDensity: .compact,
                    materialTapTargetSize: .shrinkWrap,
                  ),
                  onTap: () => _onTapMedal(item),
                  title: Row(
                    spacing: 10,
                    children: [
                      ConstrainedBox(
                        constraints: const .new(minWidth: 60),
                        child: Align(
                          alignment: .centerLeft,
                          child: MedalWidget.fromMedalInfo(
                            medal: item.uinfoMedal,
                            padding: MedalWidget.mediumPadding,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          item.anchorInfo.nickName,
                          maxLines: 1,
                          overflow: .ellipsis,
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          }),
        ),
        Divider(height: 1, color: colorScheme.outline.withValues(alpha: 0.2)),
        Padding(
          padding: const .symmetric(horizontal: 20, vertical: 4),
          child: Row(
            mainAxisAlignment: .spaceBetween,
            children: [
              TextButton(
                onPressed: widget.onShowSettings,
                child: const Text('展示设置'),
              ),
              TextButton(
                onPressed: () {
                  Get.back();
                  Get.key.currentState!
                      .push(
                        PublishRoute(
                          transitionDuration: const Duration(milliseconds: 150),
                          pageBuilder: (_, _, _) => const FansMedalPage(),
                          transitionBuilder: (_, animation, _, child) =>
                              FadeTransition(opacity: animation, child: child),
                        ),
                      )
                      .whenComplete(widget.controller.getUserMedal);
                },
                child: const Text('勋章管理'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
