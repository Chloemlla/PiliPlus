# 特性剖面与实施计划（2026-12-03）

> 来源：用户给定的两组特性清单（PiliNara 的功能清单）。
> 参考实现：`dev4harmony/PiliNara`（`ohos` 分支，2026-11-30，PiliPlus 衍生）已浅克隆到
> `F:\tmp\PiliNara-ref` 只读对照；本仓为 `Chloemlla/PiliPlus`，HEAD `c49712b98`
> （上游 PiliPlus `217fb54f5` Release 2.2.1）。
> 本文把所有条目落到「现状证据 → 参考实现 → 改动面 → 步骤 → 验收判据」，
> 未列入本文的改动一律不做；行号以本仓 HEAD 为准，参考实现行号以 PiliNara 克隆为准。

## 0. 总览

状态含义：**已有**＝本仓已具备；**部分**＝有基础、缺指定能力；**缺失**＝需新增。

| # | 特性 | 状态 | 批次 |
|---|---|---|---|
| A1 | 弹幕屏蔽列表式菜单 / 复杂正则 | 部分（列表已有，复杂正则与校验缺失） | B4 |
| A2 | 弹幕屏蔽列表导入/导出 | 缺失 | B1+B4 |
| A3 | SponsorBlock「快进到片段中间时跳过」 | 缺失 | B4 |
| A4 | 高能进度条高斯核 + 本地计算 | 缺失（仅远端 PBP） | B4 |
| B1 | 推荐流过滤扩展（UP 名/屏蔽用户/无权查看） | 部分 | B2 |
| B2 | 过滤器应用到相关/热门/分区/搜索 | 部分（相关、热门已有；搜索缺标题过滤） | B2 |
| B3 | 推荐流共享白名单 + 一键加白 | 缺失 | B1+B2 |
| B4 | 动态流过滤（关键词/屏蔽用户/带货/无权/充电） | 部分（关键词、带货已有） | B3 |
| B5 | 评论过滤（关键词/屏蔽用户/低等级/带货/UP 豁免） | 部分（关键词、带货、黑名单已有） | B3 |
| B6 | App+Web 推荐流合并模式 | 缺失 | B2 |
| B7 | UP 主自定义备注（空间页/关注列表） | 缺失 | B5 |
| B8 | 备注替换昵称（13 处名字位） | 缺失 | B5 |
| B9 | 楼中楼评论默认排序独立设置 | 部分（设置已有；缺「未设置回退主楼」与树视图排序） | B3 |
| B10 | 搜索本地关键词过滤（包含/排除） | 缺失 | B5 |
| B11 | 搜索支持 b23.tv 短链跳转 | 部分（`routePushFromUrl` 已覆盖纯链接；缺分享文案里的短链抽取） | B5 |
| B12 | 首页 App 推荐卡片「充电专属」角标 | 缺失 | B2 |
| B13 | 「显示视频推荐理由」开关 | 缺失（卡片固定显示） | B2 |
| B14 | 投币页显示当日经验/上限 | 缺失（接口 `/x/web-interface/coin/today/exp` 已有参考） | B5 |
| B15 | 直播间粉丝勋章佩戴面板 | 部分（API/列表/页面已有，缺 MD3E 面板与房间维度） | B6 |
| B16 | 直播间 DLNA 投屏 + HLS 优先 | 部分（DLNA 页面已有，缺直播入口与 HLS 选择） | B6 |
| B17 | 直播 SC 卡片显示发送时间 | 部分（聊天流内嵌卡已显示，缺独立面板/全屏） | B6 |
| B18 | 直播小窗底部控制栏 | 部分（小窗底栏已有播控，缺刷新/弹幕） | B6 |
| B19 | Windows SMTC | 缺失（Linux MPRIS 已有） | B7 |
| B20 | Linux MPRIS | **已有**（`audio_service_mpris`） | — |
| B21 | 音频焦点处理重构 | 部分（66 行旧实现） | B7 |

批次原则：

- 一批只改一组不相交文件，独立提交、独立过 CI；上一批 CI 未绿不进下一批。
- 每批推送后按 §11 的判据核对 **全部** job（Analyze/Test、Android、iOS、macOS、Linux、Windows），
  不只盯 Analyze。
- 用户可见批次必须同提交更新 `lib/pages/onboarding/whats_new_data.dart`；纯文档/CI 批次除外。
- 本地不跑 Flutter/Gradle 构建与测试；推送前只跑 `python tool/check_import_boundaries.py`
  与 `git diff --check`（以及 `dart format --output=none` 作文本检查）。

---

## 1. B1 基础组件（所有过滤/列表类特性的前置）

### 1.1 列表编辑器 `ListEditorDialog`

- 现状：设置项关键词走「使用|隔开」的单文本框，`lib/pages/setting/models/model.dart:224-287`
  （`getBanWordModel` 把整串编译成一个 `RegExp`，`?onChanged: ValueChanged<RegExp>`）。
  没有可视化的逐项增删改。
- 参考：PiliNara `lib/pages/setting/widgets/list_editor_dialog.dart`（315 行，
  支持逐项编辑、添加、删除、逐项正则校验标注；`allowEdit: false` 时改为可复制文本）。
  PiliNara `lib/pages/setting/models/model.dart:234-286` 的 `getListBanWordModel`、
  `:291+` 的 `getListUidWithNameModel`（带用户名显示）。
- 改动面：
  - 新增 `lib/pages/setting/widgets/list_editor_dialog.dart`（把 `material_ui` 导入换成
    `package:flutter/material.dart`；其余逻辑照搬）。
  - `lib/pages/setting/models/model.dart`：新增 `getListBanWordModel`、`getListUidModel`、
    `getListUidWithNameModel`；旧 `getBanWordModel` 保留给其它调用点，逐批迁移。
- 判据：`dart format` 无改动、Analyze 通过；设置页关键词编辑可逐项增删、非法正则就地标红、
  保存后持久化格式为换行分隔。

### 1.2 关键词逐行独立编译

- 现状：`Pref.banWordForRecommend`（`lib/utils/storage_pref.dart:290-297`）是原始字符串，
  `RecommendFilter.rcmdRegExp = RegExp(Pref.banWordForRecommend)`（`lib/utils/recommend_filter.dart:10-14`）
  与 `ReplyGrpc.replyRegExp`（`lib/grpc/reply.dart:15-19`）、`DynamicsDataModel` 的关键词
  （`lib/models/dynamics/result.dart:42-48`）都是**整串一条正则**；`|` 是唯一的“多项”手段，
  且 `\1` 反向引用、具名组、非法项会互相串扰。
- 参考：PiliNara `lib/utils/storage_pref.dart:1116-1174`
  （`parseBanWordItems` 兼容旧 `|` 格式与新换行格式、`compileBanWord` 逐项 try/catch、
  `isBanWordPatternValid`），消费方改为 `List<RegExp>`（PiliNara `recommend_filter.dart:12-23`、
  `grpc/reply.dart`）。
- 改动面：`lib/utils/storage_pref.dart`（新增三个静态方法，**不改旧键名**）；
  `recommend_filter.dart`、`grpc/reply.dart`、`models/dynamics/result.dart` 的字段类型
  `RegExp` → `List<RegExp>`，匹配处 `any((re) => re.hasMatch(...))`。
- 迁移：旧值 `"a|b|c"` 按 PiliNara 规则解析（含正则语法的整串不拆），无数据丢失；
  首次保存后写换行格式。
- 判据：单测级判据（CI `flutter test` 已有的测试目录）或静态判据：
  两行同名具名组不再互相影响、非法行只跳过自身。此条属 B1，B2/B3 直接受益。

### 1.3 共享白名单存储与一键加白

- 现状：无白名单；黑名单为 `GlobalData().blackMids`（`lib/utils/global_data.dart:14`），
  存 `localCache`，键 `blackMids`（`lib/utils/storage_key.dart:303`），读写
  `lib/utils/storage_pref.dart:68-87`；导出/导入在 `lib/utils/config_archive.dart:204、251-257`。
- 参考：PiliNara `lib/utils/user_whitelist.dart`（24 行：`contains/save/add`）、
  `lib/utils/storage_pref.dart:125-168`（`whitelistMids`）、`lib/utils/global_data.dart`
  （`whitelistMids` + `whereNotBlocked` 扩展：白名单优先于黑名单）。
- 改动面：
  - 新增 `lib/utils/user_whitelist.dart`；`storage_pref.dart`/`storage_key.dart`/`global_data.dart`
    各加 `whitelistMids`；`config_archive.dart` 的导出/导入/meta 清单同步加入。
  - 一键加白入口：视频卡片菜单 `lib/common/widgets/video_popup_menu.dart:264-311`（拉黑动作旁）、
    动态作者面板 `lib/pages/dynamics/widgets/author_panel.dart:374-393`、
    UP 主页 `lib/pages/member/controller.dart:195-215`。
  - 设置入口：推荐/动态/评论三个设置页各加「白名单用户」项（`getListUidWithNameModel`），
    或统一放一个「过滤白名单」子页（推荐后者，避免三处重复维护）。
- 判据：加白后该 UP 在推荐、动态、评论三处都不被过滤（白名单优先于黑名单）；
  设置备份 ZIP 可往返；加白 UI 可从三个入口触发并立即可见。

---

## 2. B2 推荐流过滤（B1/B2/B3/B6/B12/B13）

### 2.1 现状

- 过滤本体：`lib/utils/recommend_filter.dart:1-52`（时长、播放量/点赞率、标题、已关注豁免、
  相关视频开关）；分区关键词在 `lib/http/video.dart:49-50、129-133、211-213`。
- 入口：
  - Web 推荐 `lib/http/video.dart:59-107`（`_filterWebRcmd:109-116`，只有 goto/黑名单）
  - App 推荐 `lib/http/video.dart:138-203`（`_filterAppRcmd:118-135`，含 `can_play != 1`、黑名单、分区）
  - 热门 `lib/http/video.dart:218-236`（`_filterHotAndRank:205-215`）
  - 分区/排行 `lib/http/video.dart:957-974`
  - 相关视频 `lib/http/video.dart:408-426`（受 `applyFilterToRelatedVideos` 控制）
  - 搜索 `lib/http/search.dart:48-122` + `lib/models/search/result.dart:30-52`（仅黑名单）
  - 推荐页 controller `lib/pages/rcmd/controller.dart:30-41`（按来源分派，无过滤）
- 模型字段：`BaseVideoItemModel`（`lib/models/model_video.dart:18-35`，owner/stat/duration）；
  App 推荐 `lib/models/home/rcmd/result.dart:7-53`（无 like、无 tname、有 can_play 原始 JSON）；
  热门 `lib/models/model_hot_video_item.dart:8-49`（`charging_pay` 只转 badge 字符串，未保留 bool）；
  搜索 `lib/models/search/result.dart:186-222`（有 owner/stat，无充电字段）。
- 设置页：`lib/pages/setting/models/recommend_settings.dart:15-111`。

### 2.2 目标改动

1. **UP 名称关键词**：`RecommendFilter` 增加 `upNameRegExps`；Web/App/热门/排行/相关都判断
   `owner.name`。设置项 `SettingBoxKey.banWordForRecommendUpName`。
2. **推荐流屏蔽用户**：复用全局 `blackMids`（已生效于多数入口），补 `filterUser(mid)`
   集中在 `filterAll`；搜索已用黑名单，无需重复。
3. **白名单优先**：`filterWithExempt`/`filterAll` 最前判断 `UserWhitelist.contains(mid)` → 不过滤；
   `_filterAppRcmd/_filterWebRcmd/_filterHotAndRank` 同步。
4. **无权查看/充电专属**：
   - App 推荐：把 `can_play` 落到 `RcmdVideoItemAppModel.canPlay`，新增设置项「屏蔽无权查看视频」。
   - Web 推荐/热门：模型增加 `charging_pay`/`is_upower_exclusive`（字段形态参照
     `lib/models_new/later/list.dart:144`、`lib/models_new/video/video_detail/data.dart:33`），
     先按原始 JSON 判断，模型字段仅用于角标。**若实际响应无该字段，则仅在 App 推荐生效并记录挂起**。
5. **多入口**：`applyFilterToRelatedVideos` 已有；新增「也应用于热门」「也应用于分区排行」
   「也应用于搜索结果（仅标题+屏蔽用户）」三个开关；搜索在
   `lib/models/search/result.dart:30-52` 的 map 链上追加 `RecommendFilter.searchShouldRemove`。
6. **合并模式**：`RcmdSource` 增加 `mixed`（`lib/models/common/rcmd_source.dart:11-21`）；
   `RcmdController.customGetData` 并发拉 App+Web，按 `aid/bvid` 去重后交错合并
   （参考 PiliNara `lib/pages/rcmd/controller.dart:30-83`）。旧值迁移：`rcmdSource` 索引不变，
   `mixed` 追加在末尾。
7. **充电角标**：`RcmdVideoItemAppModel.canPlay != 1` 时卡片封面加「充电专属」
   （参考 PiliNara `video_card_v.dart:180-185、390-397`；本仓对应
   `lib/common/widgets/video_card/video_card_v.dart` 封面构建处）。
8. **推荐理由开关**：`SettingBoxKey.showRcmdReason`（默认 true）；卡片中
   `lib/common/widgets/video_card/video_card_v.dart:180-184` 的 `rcmdReason` 与 `isFollowed` 徽标
   按开关显示。

### 2.3 改动面（B2 批次）

`lib/utils/recommend_filter.dart`、`lib/utils/user_whitelist.dart`（B1 产出）、
`lib/http/video.dart`、`lib/http/search.dart`、`lib/models/search/result.dart`、
`lib/models/model_rec_video_item.dart`、`lib/models/home/rcmd/result.dart`、
`lib/models/model_hot_video_item.dart`、`lib/models/common/rcmd_source.dart`、
`lib/pages/rcmd/controller.dart`、`lib/pages/setting/models/recommend_settings.dart`、
`lib/common/widgets/video_card/video_card_v.dart`、`lib/utils/storage_pref.dart`、
`lib/utils/storage_key.dart`、`lib/common/widgets/video_popup_menu.dart`、
`lib/pages/dynamics/widgets/author_panel.dart`、`lib/pages/member/controller.dart`、
`whats_new_data.dart`。

### 2.4 判据

- 设置页新增项全部可持久化、重启后生效（关键字：`gh api` 只做静态核对，实际以 App 行为为准）。
- CI 六平台 job 全绿；`tool/check_import_boundaries.py` 通过。
- 人工清单：UP 名过滤命中/放行各一例；白名单用户不被过滤；被屏蔽用户在各入口消失；
  App 推荐无权视频被过滤且角标显示；合并模式下列表交错且无重复 bvid。

---

## 3. B3 动态流与评论过滤（B4/B5）

### 3.1 动态流

- 现状：过滤集中在 `lib/models/dynamics/result.dart:22-95`（关键词文本构造 22-40、
  带货 64-70、关键词 71-79、会话级临时屏蔽 81-84）；设置 `lib/pages/setting/models/dyn_settings.dart:36-57`。
  无持久化屏蔽用户、无全局黑名单接入、无白名单、无无权查看/充电专属过滤。
- 可以参考的字段：`moduleAuthor`（mid/name/isTop）、`DynamicAddModel`（带货）、
  `ModuleBlocked`（`result.dart:166、378-393`）、`DynamicArchiveModel.badge`（1130）。
- 改动：
  - 设置项：动态关键词（迁移 `getListBanWordModel`）、动态屏蔽用户（localCache
    `dynamicsBlockedMids`）、动态白名单（共享 `whitelistMids`）、带货、无权查看、
    充电专属视频动态、动态视频（可选）。
  - `DynamicsDataModel.fromJson` 的过滤循环最前加白名单短路；随后屏蔽用户
    （`GlobalData().blackMids` + `dynamicsBlockedMids`）；无权查看用
    `moduleBlocked != null`（语义待真实响应确认）；充电专属用 `badge == '充电专属'` 近似，
    字段不足则挂起并注明。
  - **挂起项**：「UP 主本人评论/置顶评论豁免」——动态流模型没有评论条目的
    “UP 主评论”显式标记（`moduleInteraction` 只有 type+富文本），语义不成立；
    该条移到评论过滤（B5）实现（`replyControl.isUpTop/upLike/upReply` + `mid == upMid`）。

### 3.2 评论过滤

- 现状：`lib/grpc/reply.dart:12-19`（开关）、`:99-105`（`needRemoveGrpc`：
  黑名单、@ 数量、只含 @、带货、关键词）；设置 `lib/pages/setting/models/reply_settings.dart:66-98`。
  `ReplyControl.upLike/upReply/isUpTop` 与 `Member.level/mid` 均已在 proto 中可用。
- 改动：
  - `needRemoveGrpc` 增加：评论白名单短路（最高优先）、评论屏蔽用户（独立
    `replyBlockedMids`）、低等级（`member.level < minLevel`）、UP 点赞/UP 回复/置顶三类
    豁免（在等级/关键词之前判断）。
  - 设置项：关键词（列表化）、屏蔽用户（`getListUidWithNameModel`）、低等级选择、三个豁免开关、
    白名单（共享）。
  - 评论搜索 `lib/grpc/reply.dart:239-259` 补 `needRemoveGrpc`（当前未过滤）。
- 判据：同一 `needRemoveGrpc` 覆盖视频评论、动态评论、楼中楼、折叠、对话；白名单优先于黑名单；
  CI 全绿。

---

## 4. B4 弹幕与播放（A1/A2/A3/A4）

### 4.1 弹幕屏蔽（A1/A2）

- 现状：三 Tab 列表页 `lib/pages/danmaku_block/view.dart:57-152`；规则同步服务端
  `lib/pages/danmaku_block/controller.dart:34-81`；本地 `RuleFilter` 逐条正则
  `lib/models/user/danmaku_rule.dart:18-33`；页面 `dispose` 整包写本地
  `view.dart:44-49`；播放器读一次 `lib/plugin/pl_player/controller.dart:456`；
  实际过滤 `lib/pages/danmaku/controller.dart:61-90`。
- 缺口：
  1. 复杂正则：`^/(.*)/$` 剥离后固定 `caseSensitive:false`，无 flags、无校验、无 try/catch
     （`danmaku_rule.dart:21-28`、`danmaku_rule_adapter.dart:13-15`、
     `android_mmkv_storage_codec.dart:58-60`）；非法正则在 dispose/冷启动抛异常。
  2. 导入/导出：页面无入口；`showImportExportDialog` 已在
     `lib/common/widgets/dialog/export_import.dart:351-412`；ZIP 归档未包含弹幕规则
     （`lib/utils/config_archive.dart:204、251-257`）。
  3. 查询失败会以空规则覆盖本地缓存（controller 失败只 toast + dispose 写空）。
- 改动：
  - 正则：解析 `/pattern/flags`（i/m/s/u 至少支持 i/m/s），编译封装 `try/catch`，
    非法项跳过并在 UI 标红；`RuleFilter` 保存原始 pattern+flags，导出 round-trip。
  - 导入/导出：页面 AppBar action 复用 `showImportExportDialog`；导出格式
    `[{type, filter, flags?}]`；导入二分语义（仅本地 / 同步服务端，逐条 add/del 并提示
    “新增 N 删除 M”），参考 PiliNara `danmaku_block/controller.dart:80-142`。
  - 本地兜底：查询失败不覆盖本地；增删成功后立即写本地缓存（不依赖 dispose）。
  - 全量 ZIP：`config_archive` 增加弹幕规则导出/导入与 meta 登记。
- 判据：非法正则不再崩溃且不进入生效集合；导入导出往返一致；断网打开页面本地规则仍在；
  CI 全绿。

### 4.2 SponsorBlock「快进到片段中间时跳过」（A3）

- 现状：判定 `lib/pages/sponsor_block/block_mixin.dart:90-130`；起播路径
  `getFirstSegment:454-477`；执行 `onSkip:235-251`；配置页
  `lib/pages/sponsor_block/view.dart`；Pref `lib/utils/storage_pref.dart:122-139`。
- 语义（照 PiliNara）：默认只对“自然播放进入片段”（距起点 < 1s）生效；开启新开关后，
  任何落在片段内的位置（含用户拖动）都触发。参考 PiliNara `block_mixin.dart:104-108`
  （`msPos - start < 1000 || blockSkipWhenSeekIntoSegment`）。
- 改动：`SettingBoxKey.blockSkipWhenSeekIntoSegment` + `Pref` getter +
  `BlockConfigMixin` 字段 + `_onPosChanged` 条件 + 配置页 Switch。
  `onSkip` 自身触发的 seek 落在片段末尾之外，不会自触发；无需额外信号。
- 判据：默认关闭时拖到片段中间不跳（不再被拽走），自然播放进入仍跳；开启后拖入中间也跳；
  三种 skipType 行为不变；CI 全绿。

### 4.3 高能进度条本地计算（A4）

- 现状：唯一来源远端 PBP `lib/pages/video/controller.dart:1566-1602`；展示
  `lib/plugin/pl_player/view/widgets.dart:3-52`（按索引铺满，`isCurved:true` 是样条，不是高斯）；
  开关 `lib/pages/setting/models/play_settings.dart:142-148`；文件源被排除
  （`controller.dart:858`、`view.dart:904`）。
- 参考：PiliNara `lib/utils/danmaku_density_trend.dart`（203 行：分段并发拉取
  `DmGrpc.dmSegMobile`、动态窗口、高斯核、幂次、平滑、pakku 风格权重）、
  `lib/models/common/dm_chart_source.dart`（`enableOfficial`/`enableLocalDensity`/`isEnabled`）。
- 改动：
  - 新增 `lib/utils/danmaku_density_trend.dart`（移植，包名与 import 适配）；
    新增 `lib/models/common/dm_chart_source.dart` 与设置项「高能进度条数据源」
    （官方 / 本地 / 两者）。
  - `_getDmTrend`：先按来源尝试远端；失败或未开启官方时用本地计算；
    任务代次（taskId）防串视频，结果可按 cid 缓存（`localCache`，带版本/时长键）。
  - 展示层保持 `List<double>`；若保留 `isCurved` 需确认不会二次平滑失真（建议本地数据
    `isCurved:false`）。
  - 文件源：本轮不放开（弹幕文件读取链路不同，单独挂起）。
- 判据：断网/接口失败时仍显示本地高能条；同一视频切换分 P 不串数据；开关关闭时不请求；
  CI 全绿。

---

## 5. B5 名字、搜索与投币（B7/B8/B10/B11/B14）

### 5.1 UP 主备注（B7）

- 现状：无。设置页/用户页/关注列表均无备注。
- 参考：PiliNara `lib/utils/storage_pref.dart:266-292`（`remarkMids` 存 `localCache`）、
  `lib/utils/global_data.dart:43-62`（`remarkOf` / `remarkedName`，`remarkVersion` 作 Obx 订阅点）、
  `lib/pages/member/controller.dart:165、232-240`（编辑保存）、
  `lib/pages/follow/widgets/follow_item.dart:85-103`、`lib/pages/member/widget/user_info_card.dart`。
- 改动：
  - 存储：`SettingBoxKey.upRemarks`（`Map<String,String>`，mid 转字符串键，随设置备份导出；
    参照 `upIntroSkipDuration` 的 `storage_pref.dart:723-756` 范式）+ `Pref.upRemark(mid)` /
    `Pref.setUpRemark(mid, remark)`（空串即删除）+ `GlobalData().remarkVersion` 作 Obx 订阅点。
    页面禁止直接写 `GStorage.setting`（`tool/check_import_boundaries.py:189-216`），一律走 `Pref`。
  - 编辑入口：UP 空间页三点菜单/信息卡、关注列表条目长按或编辑按钮；空串保存即删除。
  - 显示：动态页/视频详情页作者名后追加 `（备注）`（PiliNara 同款）。
- 判据：备注重启后仍在；清空即删除；不同 UP 互不影响；CI 全绿。

### 5.2 备注替换昵称（B8）

- 参考：PiliNara `GlobalData.remarkReplaceName` + `remarkedName(mid, rawName)`；
  设置项在 `style_settings.dart:489-493`。
- 名字位清单（本仓需逐处替换为 `remarkedName(mid, name)`，PiliNara 已覆盖 13 处，
  本仓对应位置需在实现时逐一核对）：
  | # | 本仓位置（待实现时核对） | 说明 |
  |---|---|---|
  | 1 | `lib/common/widgets/video_card/video_card_v.dart` | 竖版卡片 UP 名 |
  | 2 | `lib/common/widgets/video_card/video_card_h.dart` | 横版卡片 UP 名 |
  | 3 | `lib/pages/video/introduction/ugc/view.dart` | 详情页作者名 |
  | 4 | `lib/pages/video/reply/widgets/reply_item_grpc.dart` | 评论作者名 |
  | 5 | `lib/pages/dynamics/widgets/author_panel.dart` | 动态作者名 |
  | 6 | `lib/pages/dynamics/widgets/up_panel.dart` | 动态 UP 面板 |
  | 7 | `lib/pages/follow/widgets/follow_item.dart` | 关注列表 |
  | 8 | `lib/pages/follow_type/widgets/item.dart` | 关注分组 |
  | 9 | `lib/pages/member/widget/user_info_card.dart` | 空间页信息卡 |
  | 10 | `lib/pages/audio/view.dart` | 音频页 |
  | 11 | `lib/pages/member_search/child/widgets/search_archive_grpc.dart` | 用户搜索作品 |
  | 12 | `lib/pages/search_panel/user/widgets/item.dart` | 用户搜索结果 |
  | 13 | 播放页顶部标题/作者行（`lib/pages/video/view.dart` 或 header） | 播放页 |
- 约束：只替换“展示用名字位”；外发文本（分享、评论、动态正文）、持久化数据、
  他人内容（如评论正文里的 @）保持原昵称。`remarkReplaceName` 默认关闭。
- 判据：开关打开后 13 处显示备注首行（无备注回退原名）；分享/评论正文不受影响；CI 全绿。

### 5.3 搜索本地关键词过滤（B10）

- 参考：PiliNara `lib/pages/search_panel/controller.dart:53-115`（`includeKeywords`/
  `excludeKeywords` + `filterKeywords` 泛型过滤 + `#标签` 扩展）；UI 入口同文件 `:118-260`。
- 本仓：`lib/pages/search_panel/controller.dart` 无该状态；各子 controller 无过滤钩子。
- 改动：在 `SearchPanelController` 增加两个 `RxList<String>` 与 `filterKeywords`，
  综合/视频/用户/番剧等子 controller 的响应处理链路上调用；关键词编辑复用 `ListEditorDialog`。
  本轮只做“包含/排除”，`#标签` 作为可选扩展（若上游模型无 tags 字段则不做）。
- 判据：过滤只影响展示，不影响分页请求参数；清空关键词恢复全量；CI 全绿。

### 5.4 b23.tv 短链搜索跳转（B11）

- 现状：搜索提交时已经先走 `PiliScheme.routePushFromUrl(text, selfHandle: true)`
  （`lib/pages/search/controller.dart:190`），纯 `b23.tv/xxxxxxx` 链接**已经可用**；
  缺口在“带分享文案的整段文本”（如“【标题】 https://b23.tv/xxxx”）会整段当关键词搜索，
  因为没有先做链接抽取。参考实现：PiliNara `search_panel/video/controller.dart:18、58-72`
  在搜索控制器里补 b23 分支。
- 改动：在 `lib/pages/search/controller.dart:190` 前调用
  `ClipboardVideoLinkHandler.extractVideoLink(text)`（`lib/utils/clipboard_video_link_handler.dart:87-128`
  已有实现），抽到链接再交给 `routePushFromUrl`；失败回退原关键词搜索，且不写搜索历史。
- 判据：纯链接与“文案+链接”两种输入都能直达视频；普通关键词不受影响；CI 全绿。
- 判据：搜索框输入 `https://b23.tv/xxxxxxx` 直接进入对应视频；非法短链回退普通搜索；CI 全绿。

### 5.5 投币页经验（B14）

- 参考：PiliNara `lib/pages/video/pay_coins/view.dart:420-460`
  （`_todayExp` + `经验值+N（今日M/50）`）。
- 本仓：`lib/pages/video/pay_coins/view.dart` 无经验展示。参考实现用
  `GET /x/web-interface/coin/today/exp`，响应 `data` 直接是今日已得经验（int），
  上限按 50 秒/天常量展示（PiliNara `lib/http/user.dart:398-406`、`lib/http/api.dart:902`）。
- 判据：投币前显示当日已得/上限；投币成功后数字刷新（若接口返回）；CI 全绿。

### 5.6 楼中楼排序回退主楼（B9）

- 现状：设置项已有（`lib/pages/setting/models/reply_settings.dart:129-137`，键
  `reply2SortType`，`lib/utils/storage_key.dart:86-87`）；楼中楼控制器已读
  `Pref.reply2SortType`（`lib/pages/video/reply_reply/controller.dart:59`）。
  但 `Pref.reply2SortType` 缺省值硬编码为 `time`（`lib/utils/storage_pref.dart:925-929`），
  未设置时**不会回退主楼**。
- 改动：`Pref.reply2SortType` 在键缺失/越界时返回 `replySortType`；设置项改为
  「跟随主楼 / 热门 / 时间」三选（选“跟随主楼”时删除该键）。
  树视图目前固定按 `ctime` 升序（`lib/pages/video/reply_reply/tree.dart:74-78、258、275`），
  需明确：选“热门”时保持服务端顺序，选“时间”时按 ctime；若产品接受“线程视图固定时间序”，
  则在 UI 上禁用并注明（本文件先按前者实现）。
- 判据：未设置时楼中楼跟随主楼；显式选择后独立生效；重启后保持；CI 全绿。

---

## 6. B6 直播增强（B15/B16/B17/B18）

### 6.1 粉丝勋章佩戴面板（B15）— 基础已有，缺交互形态

- 现状（比初稿判断多）：
  - 接口齐全：`lib/http/live.dart:888-986`（`fansMedalPanel`、`userMedalInfo`、
    `wearFansMedal`、`takeOffFansMedal`、`delFansMedal`）；模型
    `lib/models_new/live/live_fans_medal/*`。
  - 分页控制器 `lib/pages/fans_medal/controller.dart:10-110`；整页
    `lib/pages/fans_medal/view.dart`；路由 `/fansMedal`（`lib/router/app_pages.dart:212`）。
  - 输入面板按钮已存在：`lib/pages/live_room/send_danmaku/view.dart:113`；
    底栏按钮 `lib/pages/live_room/view.dart:895`；列表/佩戴逻辑
    `lib/pages/live_room/medal/medal_mixin.dart:59-209`（当前是固定 380×420 的 AlertDialog）。
  - 自动佩戴开关已有：`storage_key.dart:206`、`storage_pref.dart:1307-1308`、
    `play_settings.dart:280-285`。
- 缺口：① 不是 MD3E 底部面板（无拖拽手柄/滚动托管）；② 分页靠最后一项 build 触发，
  无 footer 与 `hasMore` 判断；③ `fansMedalPanel` 未传 `room_id/target_id`（
  `fans_medal/controller.dart:61-62`）；④ 两个入口（发送面板/底栏）行为不一致；
  ⑤ 控制器无 tag，多直播间并存时分页串状态（`block.dart:8`）。
- 改动：把勋章列表重构成内嵌 bottom panel（`PanelType.medal`，
  `lib/models/common/publish_panel_type.dart`、`lib/pages/common/publish/common_publish_page.dart:155-187`），
  改用 `ScrollController` 触底加载并消费 `hasMore`；控制器按 room/tag 隔离；
  底栏与发送面板共用同一面板。MD3E 形状依赖已有 `material_new_shapes`，无需新依赖。
- 判据：面板可拖拽、分页正确、佩戴/取消即时生效且两入口一致；CI 全绿。

### 6.2 直播间 DLNA 投屏 + HLS 优先（B16）

- 现状：DLNA 能力已有（`dlna_dart` 依赖、`lib/pages/dlna/view.dart:15-160`、
  路由 `/dlna`、Android 局域网权限），视频页投屏链路
  `lib/pages/video/controller.dart:1818-1856`；直播页无投屏入口。
  直播取流 `lib/http/live.dart:84-113`（`protocol=0,1`、`format=0,1,2`、`codec=0,1,2`），
  选流 `lib/pages/live_room/controller.dart:224-273`，URL 拼接
  `lib/utils/video_utils.dart:107-109`（会套用用户自定义 CDN，投屏时应绕过）。
- 改动：`LiveRoomController` 增加 `getLiveCastUrl()`：优先 `http_hls` + `ts`/`fmp4`
  + `avc`（排除 AV1），用 `urlInfo` 原始 host 拼接；无 HLS 回退当前流并提示。
  header 增加投屏按钮，`Get.toNamed('/dlna', parameters: {'url','title'})` 复用现有页面。
- 判据：投屏成功后电视可播；无 HLS 回退并提示；CI 全绿（真机投屏为人工项）。

### 6.3 直播 SC 显示发送时间（B17）

- 现状：聊天流内嵌 SC 卡已显示发送时间（`lib/pages/live_room/widgets/chat_panel.dart:143-149`，
  `persistentSC: true`）；独立 `SuperChatPanel` 与全屏 SC 卡走倒计时，不显示发送时间。
  卡片实现 `lib/pages/live_room/superchat/superchat_card.dart:195-219`。
- 改动：新增 `SuperChatTimeType` 枚举 + `SettingBoxKey.superChatTimeType` + 设置项
  （`play_settings.dart:287-294` 旁），卡片价格行同时渲染发送时间与倒计时；
  默认保持现有行为（持久时间/倒计时）。
- 判据：三种类型切换即时生效；聊天流卡片不受影响；CI 全绿。

### 6.4 直播小窗底部控制栏（B18）

- 现状：应用内小窗已有底部栏（播放/暂停 + 进度条），
  `lib/common/widgets/in_app_mini_player.dart:317-380`；Android 原生 PiP 已有刷新/弹幕动作
  （`android/.../AndroidHelper.java:185-211`）；桌面 PiP 复用完整直播底栏。
- 缺口：应用内小窗底栏没有刷新/重开；`InAppMiniPlayerEntry`（`:13-31`）不保存 `isLive`；
  detached 控制器未注册媒体会话回调。
- 改动：`InAppMiniPlayerEntry` 增加 `isLive` 与 `onRefresh`；直播入口
  （`live_room/controller.dart:112-137`）传入“重新取签名地址并 setDataSource”的回调；
  `_bottomBar` 按 `isLive` 增加刷新与弹幕开关。
- 判据：小窗内可一键刷新恢复卡死直播、可开关弹幕；非直播小窗不显示直播按钮；CI 全绿。

---

## 7. B7 桌面与系统集成（B19/B21；B20 已具备）

### 7.1 Windows SMTC（B19）

- 现状：Windows 上**完全没有**媒体控制：`main.dart:115-129` 的延迟初始化把 Windows
  排除在 `setupServiceLocator()` 之外，`service_locator.dart` 因而没有 handler；
  `audio_handler.dart:38-73` 无 Windows 分支；`windows/runner/` 无 SMTC 原生代码；
  依赖里没有 `audio_service_win`。
- 参考：PiliNara 用 `audio_service_win` git 依赖（`pubspec.yaml:49-53`）+ Windows 分支 +
  封面 `.webp → .jpg`；其 CHANGELOG 还记录过“SMTC 从未启用：补调 setupServiceLocator”。
- 改动（二选一，优先 A）：
  - A. 引入 `audio_service_win`，放开 `main.dart` 的 Windows 初始化，
    `audio_handler` 增加 Windows 分支；封面优先本地缓存并对 WebP 走 jpg 变体。
  - B. 自写 `windows/runner/smtc_handler.{h,cpp}` + MethodChannel（镜像
    `native_media_notification_service.dart` 的 updateMetadata/updatePlayback/stop）。
- 依赖变更需单独提交依赖与锁文件，先确认 Windows job 能解析；再提交功能。
- 判据：Windows job 构建通过；真机 SMTC 出现、可播放/暂停/切集/快退快进（人工项）；
  封面显示正常；CI 其余平台不受影响。

### 7.2 音频焦点重构（B21）

- 现状：`lib/services/audio_session.dart`（66 行）只处理 duck/pause/unknown；
  无“与竞品同时播放”的 GAIN 豁免、无运行期重配置；`setActive` 调用点仅
  `pl_player/controller.dart:1422,1434` 与 `audio/controller.dart:272-282`。
  双击中间的重播路径直接 `videoPlayerController!.play()`（`controller.dart:1579`），
  绕过底层 `play()`（不申请焦点）；小窗 detached 控制器未注册媒体会话回调。
- 参考：PiliNara `lib/services/audio_session.dart`（115 行，平台区分、GAIN 豁免、
  统一播放路径）。
- 改动：移植事件处理与平台分支；新增“允许与其他应用同时播放”开关
  （`storage_key.dart:51/71` 附近 + `play_settings.dart:399-407` 附近），
  开关变化时重配置会话；`onDoubleTapCenter` 改走 `play()`；`stream.playing=false`
  时区分外部暂停与播放器自停。
- 判据：Android/iOS 中断恢复符合平台语义；竞品 GAIN 时本应用不被暂停（人工项）；
  CI 全绿。

## 8. 明确挂起项

| 项 | 理由 |
|---|---|
| 动态「UP 主本人评论/置顶评论豁免」 | 动态流模型没有评论条目的 UP 标记；该需求移到评论过滤（B5）实现，动态流不做 |
| App 推荐点赞率过滤 | App 推荐接口不返回点赞数（现有只从推荐文案猜），数据不足；保留设置但仅对标 Web/热门/相关 |
| PGC 番剧排行过滤 | 模型无 owner mid，无法套用 |
| 文件源高能进度条 | 离线弹幕读取链路与在线不同，单独评估 |
| 搜索 `#标签` 过滤 | 依赖搜索模型返回标签；本仓模型未确认，先不做 |

## 9. 批次与依赖

| 批次 | 内容 | 主要文件组 | 依赖 |
|---|---|---|---|
| B1 | ListEditorDialog、逐行关键词、白名单存储/管理 | setting widgets/models、storage_pref/key、global_data、user_whitelist、config_archive | 无 |
| B2 | 推荐流过滤扩展、合并模式、充电角标、推荐理由开关、一键加白 | recommend_filter、http/video、search、rcmd、video_card、models | B1 |
| B3 | 动态流与评论过滤 | models/dynamics、grpc/reply、dyn_settings、reply_settings | B1 |
| B4 | 弹幕屏蔽、SponsorBlock、高斯进度条 | danmaku_block、danmaku_rule、config_archive、sponsor_block、danmaku_density_trend、video/controller | B1 |
| B5 | 备注、替换昵称、搜索过滤、b23、投币经验 | global_data、storage、member/follow、search_panel、pay_coins | B1 |
| B6 | 直播：勋章、DLNA、SC 时间、小窗控制栏 | live_room/*、super_chat_time_type、services | 无（可并行） |
| B7 | Windows SMTC、音频焦点 | pubspec、audio_handler、audio_session、main | 无（平台限定） |

每批的验收统一如下（§10）：

1. `python tool/check_import_boundaries.py` 通过；`git diff --check` 无告警。
2. `dart format --output=none` 对改动文件 0 changed（仅作语法/格式文本检查）。
3. 推送后 `gh run list --commit <sha>` 找到 run，逐个 job 等 `completed/success`
   （check-runs 只作旁证，见方法论坑 95）。
4. 用户可见改动同提交更新 `WhatsNewData.pages`（docs/flutter-build-whats-new.md 契约）。
5. 每批提交信息写清：改了什么、为什么、验收判据；GPG 签名 `%G?` = `G`。
6. 人工清单按各节“判据”记录在批次提交说明或本文件追加的「执行记录」中。

### 本轮 CI 坑（已验证，供后续引用）

1. **AGP 懒加载下载 NDK 被截断，失败信息指向配置阶段而非下载**：run `47124373863` 的 Release Android 报
   `A problem occurred configuring project ':app' > Process 'sdkmanager' finished with non-zero exit value 1`，
   真正原因在其上一行 `Warning: ... NDK (Side by side) 28.2.13676358: Error reading Zip content`。
   AGP 不会重试。已在 `build.yml` 增 `Install Android NDK` 步骤：从 `FlutterExtension.kt` 读默认版本（回退 28.2.13676358），
   已装则跳过，失败清半截目录与 sdkmanager 缓存后最多 3 次重试，最后校验 `source.properties`。

2. **Windows 的 SMTC 只能用 SDK 自带的 C ABI，C++/WinRT 的 `windows.media.interop.h` 不存在**：`C1083`。
   正确落法（本机 `cl /std:c++17` + SDK 10.0.26100 头文件实测通过）：
   - 头文件 `um/SystemMediaTransportControlsInterop.h`，接口是**全局** `::ISystemMediaTransportControlsInterop`（不在 `ABI::Windows::Media` 下）；
   - `IMusicDisplayProperties` 没有 `put_AlbumTitle`（在 `IMusicDisplayProperties2` 上），不填 album；
   - `windows.media.h` 只特化 runtime-class 指针对的 `TypedEventHandler`，且 `ITypedEventHandler_impl::Invoke` 用**默认接口**类型；
   - `MethodChannel::InvokeMethod(method, args, result)` 没有 reply/error 回调重载；
   - 枚举常量带 `__x_ABI_` 前缀，用 `ABI::Windows::Media::` 限定。

3. **macOS job `cancelled` 且 `steps=0`、`runner_name` 为空 = runner 容量问题，不是代码**：对比同提交 run 的 mac job
   （`47124373863`，14 步全绿，含 hdiutil 打 DMG）即可排除回归；处置为 `POST /actions/jobs/{id}/rerun`，不要改代码。
4. **同一次 push 可能只产出一个 run，多个本地提交共用一个 run**：以 `head_sha` 定位 run，用 run 里的 job 列表判断覆盖范围，
   不要按提交数推算应有多少 run。

## 10. 执行记录

| 批次 | 状态 | 提交 | CI | 备注 |
|---|---|---|---|---|
| 文档 | 进行中 | — | — | 本文件 |
| B1 | 已推送，CI 全绿 | `eae1767d5` | 6/6 success | ListEditorDialog、逐行关键词、白名单存储 |
| B2 | 已推送，mac 打包失败已修 | `caf8fcbf5` | 5/6，mac 为 runner 网络问题 | 推荐过滤扩展、白名单入口、合并模式 |
| B3 | 已推送（并入 3dac7fd92 运行） | `ace7003fc` | 首次 Analyze 失败，已修 | 动态/评论过滤、UP 豁免 |
| B4 | 已推送（同上） | `2e1df66a3` | 同上 | 弹幕屏蔽 I/O、seek 跳过、本地高能条 |
| B5 | 已推送（同上） | `427d4d6bb` | 类型错误已修（`23e003aa3`） | 备注/替换昵称、搜索过滤、b23、投币经验 |
| CI | macOS 打包改用 hdiutil | `026ee5f1e` | — | 去掉 `npm install -g create-dmg` 的网络依赖 |
| B6 | 已推送 | `7209fa5a5` | 与 B5 修复同批验证 | 勋章底部面板、投屏、SC 时间、小窗刷新 |
| B7 | 已推送 | `2a1a142ea` | Analyze/Android/iOS/macOS/Linux 全绿；Windows 因 `windows.media.interop.h` 不存在失败，改 C ABI（`b5a3fad29`）重验中 | Windows SMTC（原生桥）、音频焦点重构 |
| B7 修复 | 已推送 | `71497c77b` `b5a3fad29` `ef01b95db` `a3ae1ff3b` | `a3ae1ff3b`：Analyze/Android/iOS/Linux/**Windows** 全绿；mac 因 runner 未分配而 cancelled（`steps=0`，重跑中） | unused import；SMTC 按 SDK 实际头文件改用 C ABI；Windows 不建 audio_session |
| CI 修复 | 已推送 | `b7a5a6918` | Android 转绿（`NDK 28.2.13676358 installed on attempt 1`） | AGP 懒加载 NDK 被截断导致 configure 失败，改为先显式安装+重试 |
| B9 补充 | 已推送 | `220e05571` / `e1a6976ce` | 待验 | 楼中楼排序回退主楼；勋章管理页恢复全量 |
