import 'dart:io';

import 'package:pili_plus/common/widgets/gesture/horizontal_drag_gesture_recognizer.dart'
    show deviceTouchSlop;
import 'package:pili_plus/common/widgets/pair.dart';
import 'package:pili_plus/http/constants.dart';
import 'package:pili_plus/models/common/bar_hide_type.dart';
import 'package:pili_plus/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:pili_plus/models/common/dm_chart_source.dart';
import 'package:pili_plus/models/common/dynamic/dynamics_type.dart';
import 'package:pili_plus/models/common/dynamic/up_panel_position.dart';
import 'package:pili_plus/models/common/follow_order_type.dart';
import 'package:pili_plus/models/common/member/tab_type.dart';
import 'package:pili_plus/models/common/mine_tab_type.dart';
import 'package:pili_plus/models/common/msg/msg_unread_type.dart';
import 'package:pili_plus/models/common/nav_bar_config.dart';
import 'package:pili_plus/models/common/rcmd_source.dart';
import 'package:pili_plus/models/common/reply/reply_sort_type.dart';
import 'package:pili_plus/models/common/sponsor_block/segment_type.dart';
import 'package:pili_plus/models/common/sponsor_block/skip_type.dart';
import 'package:pili_plus/models/common/super_chat_time_type.dart';
import 'package:pili_plus/models/common/super_chat_type.dart';
import 'package:pili_plus/models/common/super_resolution_type.dart';
import 'package:pili_plus/models/common/theme/theme_type.dart';
import 'package:pili_plus/models/common/video/base_quality.dart';
import 'package:pili_plus/models/common/video/cdn_type.dart';
import 'package:pili_plus/models/common/video/subtitle_pref_type.dart';
import 'package:pili_plus/models/common/video/video_decode_type.dart';
import 'package:pili_plus/models/user/danmaku_rule.dart';
import 'package:pili_plus/models/user/info.dart';
import 'package:pili_plus/pages/setting/pages/fullscreen_sc.dart'
    show kFullScreenSCWidth;
import 'package:pili_plus/plugin/pl_player/models/audio_output_type.dart';
import 'package:pili_plus/plugin/pl_player/models/bottom_progress_behavior.dart';
import 'package:pili_plus/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:pili_plus/plugin/pl_player/models/hwdec_type.dart';
import 'package:pili_plus/plugin/pl_player/models/long_press_speed_formula.dart';
import 'package:pili_plus/plugin/pl_player/models/play_repeat.dart';
import 'package:pili_plus/utils/device_utils.dart';
import 'package:pili_plus/utils/buvid_store.dart';
import 'package:pili_plus/utils/extension/iterable_ext.dart';
import 'package:pili_plus/utils/global_data.dart';
import 'package:pili_plus/utils/platform_utils.dart';
import 'package:pili_plus/utils/setting_secret_store.dart';
import 'package:pili_plus/utils/storage.dart';
import 'package:pili_plus/utils/storage_key.dart';
import 'package:pili_plus/utils/utils.dart';
import 'package:crypto/crypto.dart';
import 'package:flex_seed_scheme/flex_seed_scheme.dart' show FlexSchemeVariant;
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:flutter/material.dart';

abstract final class Pref {
  static final Box _setting = GStorage.setting;
  static final Box _video = GStorage.video;
  static final Box _localCache = GStorage.localCache;

  static UserInfoData? get userInfoCache =>
      GStorage.userInfo.get('userInfoCache');

  static List<double> get dynamicDetailRatio => List<double>.from(
    _setting.get(
      SettingBoxKey.dynamicDetailRatio,
      defaultValue: const [60.0, 40.0],
    ),
  );

  static Set<int> get blackMids =>
      _localCache.get(LocalCacheKey.blackMids, defaultValue: <int>{});

  static set blackMids(Set<int> blackMidsSet) =>
      _localCache.put(LocalCacheKey.blackMids, blackMidsSet);

  static RuleFilter get danmakuFilterRule => _localCache.get(
    LocalCacheKey.danmakuFilterRules,
    defaultValue: RuleFilter.empty(),
  );

  static set danmakuFilterRule(RuleFilter value) =>
      _localCache.put(LocalCacheKey.danmakuFilterRules, value);

  static void setBlackMid(int mid) => _localCache.put(
    LocalCacheKey.blackMids,
    GlobalData().blackMids..add(mid),
  );

  static void removeBlackMid(int mid) => _localCache.put(
    LocalCacheKey.blackMids,
    GlobalData().blackMids..remove(mid),
  );

  /// 共享白名单：mid -> 显示名。白名单优先于一切屏蔽规则。
  /// 兼容历史 Set<int> 与字符串键写法，读取后统一为 int 键 Map。
  static Map<int, String> get whitelistMids {
    final data = _localCache.get(LocalCacheKey.whitelistMids);
    if (data is Set) {
      final map = <int, String>{};
      for (final mid in data) {
        if (mid is int) map[mid] = 'UID:$mid';
      }
      _localCache.put(LocalCacheKey.whitelistMids, map);
      return map;
    }
    if (data is Map) {
      final map = <int, String>{};
      for (final entry in data.entries) {
        final key = entry.key;
        int? uid;
        if (key is int) {
          uid = key;
        } else if (key is String) {
          uid = int.tryParse(key);
        }
        if (uid != null && entry.value is String) {
          map[uid] = entry.value as String;
        }
      }
      return map;
    }
    return <int, String>{};
  }

  static set whitelistMids(Map<int, String> value) =>
      _localCache.put(LocalCacheKey.whitelistMids, value);

  /// UP 主自定义备注：mid -> 备注文本（可多行，首行用于替换昵称）。
  static Map<int, String> get remarkMids {
    final data = _localCache.get(LocalCacheKey.remarkMids);
    if (data is! Map) return <int, String>{};
    final map = <int, String>{};
    for (final entry in data.entries) {
      final key = entry.key;
      final value = entry.value;
      final mid = key is int ? key : int.tryParse('$key');
      if (mid == null || value is! String) continue;
      final remark = value.trim();
      if (remark.isNotEmpty) map[mid] = remark;
    }
    return map;
  }

  static set remarkMids(Map<int, String> value) =>
      _localCache.put(LocalCacheKey.remarkMids, value);

  /// 备注首行替换原昵称显示；默认关闭。
  static bool get remarkReplaceName =>
      _setting.get(SettingBoxKey.remarkReplaceName, defaultValue: false);

  /// 动态流屏蔽用户（仅动态流生效，与全局黑名单分开）。
  static Set<int> get dynamicsBlockedMids => _localCache.get(
    LocalCacheKey.dynamicsBlockedMids,
    defaultValue: <int>{},
  );

  static set dynamicsBlockedMids(Set<int> value) =>
      _localCache.put(LocalCacheKey.dynamicsBlockedMids, value);

  /// 评论屏蔽用户（仅评论生效）。
  static Set<int> get replyBlockedMids => _localCache.get(
    LocalCacheKey.replyBlockedMids,
    defaultValue: <int>{},
  );

  static set replyBlockedMids(Set<int> value) =>
      _localCache.put(LocalCacheKey.replyBlockedMids, value);

  /// 供设置模型写入任意配置值，避免页面层直接操作设置盒子
  /// （`tool/check_import_boundaries.py` 限制页面新增裸写）。
  static Future<void> setSetting(String key, Object? value) =>
      _setting.put(key, value);

  static MemberTabType get memberTab =>
      MemberTabType.values[_setting.get(
        SettingBoxKey.memberTab,
        defaultValue: 0,
      )];

  static int get _themeTypeInt => _setting.get(
    SettingBoxKey.themeMode,
    defaultValue: ThemeType.system.index,
  );

  static ThemeType get themeType => ThemeType.values[_themeTypeInt];

  static ThemeMode get themeMode => switch (_themeTypeInt) {
    0 => ThemeMode.light,
    1 => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  static List<double> get springDescription => List<double>.from(
    _setting.get(SettingBoxKey.springDescription) ??
        // duration: 0.3, bounce: 0.0
        const [1.0, 438.64908449286037, 41.88790204786391],
  );
  //   [0.5, 100.0, 2.2 * math.sqrt(50)], // [mass, stiffness, damping]

  static List<double> get speedList => List<double>.from(
    _video.get(
      VideoBoxKey.speedsList,
      defaultValue: const [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 3.0],
    ),
  );

  static List<Pair<SegmentType, SkipType>> get blockSettings {
    final list = _setting.get(SettingBoxKey.blockSettings) as List?;
    if (list == null || list.length > SegmentType.values.length) {
      return SegmentType.values
          .map((i) => Pair(first: i, second: SkipType.skipOnce))
          .toList();
    }
    return SegmentType.values
        .map(
          (item) => Pair<SegmentType, SkipType>(
            first: item,
            second: item.index < list.length
                ? .values[list[item.index]]
                : .skipOnce,
          ),
        )
        .toList();
  }

  static List<Color> get blockColor {
    final list = _setting.get(SettingBoxKey.blockColor) as List?;
    if (list == null || list.length != SegmentType.values.length) {
      return SegmentType.values.map((i) => i.color).toList();
    }
    return SegmentType.values.map((item) {
      final String e = list[item.index];
      final color = e.isNotEmpty ? int.tryParse('FF$e', radix: 16) : null;
      return color != null ? Color(color) : item.color;
    }).toList();
  }

  static bool get feedBackEnable =>
      _setting.get(SettingBoxKey.feedBackEnable, defaultValue: false);

  static int get picQuality =>
      _setting.get(SettingBoxKey.defaultPicQa, defaultValue: 10);

  static DynamicBadgeMode get dynamicBadgeType =>
      DynamicBadgeMode.values[_setting.get(
        SettingBoxKey.dynamicBadgeMode,
        defaultValue: DynamicBadgeMode.number.index,
      )];

  static DynamicBadgeMode get msgBadgeMode =>
      DynamicBadgeMode.values[_setting.get(
        SettingBoxKey.msgBadgeMode,
        defaultValue: DynamicBadgeMode.number.index,
      )];

  static Set<MsgUnReadType> get msgUnReadTypeV2 =>
      (_setting.get(SettingBoxKey.msgUnReadTypeV2) as List?)
          ?.map((index) => MsgUnReadType.values[index])
          .toSet() ??
      MsgUnReadType.values.toSet();

  static NavigationBarType get defaultHomePage =>
      NavigationBarType.values[defaultHomePageIndex];

  static int get defaultHomePageIndex => _setting.get(
    SettingBoxKey.defaultHomePage,
    defaultValue: NavigationBarType.home.index,
  );

  static int get previewQ =>
      _setting.get(SettingBoxKey.previewQuality, defaultValue: 100);

  static double get smallCardWidth => (_setting.get(
    SettingBoxKey.smallCardWidth,
    defaultValue: 240.0,
  ) as num).toDouble();

  static double get recommendCardWidth => (_setting.get(
    SettingBoxKey.recommendCardWidth,
    defaultValue: 240.0,
  ) as num).toDouble();

  static UpPanelPosition get upPanelPosition =>
      UpPanelPosition.values[_setting.get(
        SettingBoxKey.upPanelPosition,
        defaultValue: UpPanelPosition.leftFixed.index,
      )];

  static FullScreenMode get fullScreenMode {
    int? index = _setting.get(SettingBoxKey.fullScreenMode);
    if (index == null) {
      final FullScreenMode mode = horizontalScreen && DeviceUtils.isTablet
          ? .none
          : .auto;
      _setting.put(SettingBoxKey.fullScreenMode, mode.index);
      return mode;
    }
    return FullScreenMode.values[index];
  }

  static BtmProgressBehavior get btmProgressBehavior =>
      BtmProgressBehavior.values[_setting.get(
        SettingBoxKey.btmProgressBehavior,
        defaultValue: BtmProgressBehavior.alwaysShow.index,
      )];

  static SubtitlePrefType get subtitlePreferenceV2 =>
      SubtitlePrefType.values[_setting.get(
        SettingBoxKey.subtitlePreferenceV2,
        defaultValue: SubtitlePrefType.off.index,
      )];

  static bool get useRelativeSlide =>
      _setting.get(SettingBoxKey.useRelativeSlide, defaultValue: false);

  static int get sliderDuration =>
      _setting.get(SettingBoxKey.sliderDuration, defaultValue: 90);

  static int get defaultVideoQa => _setting.get(
    SettingBoxKey.defaultVideoQa,
    defaultValue: VideoQuality.super8k.code,
  );

  static int get defaultVideoQaCellular => _setting.get(
    SettingBoxKey.defaultVideoQaCellular,
    defaultValue: VideoQuality.high1080.code,
  );

  static int get defaultAudioQa => _setting.get(
    SettingBoxKey.defaultAudioQa,
    defaultValue: AudioQuality.hiRes.code,
  );

  static int get defaultAudioQaCellular => _setting.get(
    SettingBoxKey.defaultAudioQaCellular,
    defaultValue: AudioQuality.k192.code,
  );

  static List<VideoDecodeFormatType> get preferCodecs {
    final codecs = _setting.get(SettingBoxKey.preferCodecs);
    if (codecs is List) {
      return codecs.map((i) => VideoDecodeFormatType.values.byName(i)).toList();
    }
    return const <VideoDecodeFormatType>[.AVC, .AV1];
  }

  static List<VideoDecodeFormatType> get preferCodecsCellular {
    final codecs = _setting.get(SettingBoxKey.preferCodecsCellular);
    if (codecs is List) {
      return codecs.map((i) => VideoDecodeFormatType.values.byName(i)).toList();
    }
    return preferCodecs;
  }

  static String get hardwareDecoding => _setting.get(
    SettingBoxKey.hardwareDecoding,
    defaultValue: HwDecType.kHwdec,
  );

  static String get videoSync =>
      _setting.get(SettingBoxKey.videoSync, defaultValue: 'display-resample');

  static String get autosync => _setting.get(
    SettingBoxKey.autosync,
    defaultValue: Platform.isAndroid ? '30' : '0',
  );

  static CDNService get defaultCDNService {
    if (_setting.get(SettingBoxKey.CDNService) case final String cdnName) {
      return CDNService.values.byName(cdnName);
    }
    return CDNService.backupUrl;
  }

  static String get banWordForRecommend =>
      _setting.get(SettingBoxKey.banWordForRecommend, defaultValue: '');

  static String get banWordForRecommendUpName => _setting.get(
    SettingBoxKey.banWordForRecommendUpName,
    defaultValue: '',
  );

  static String get banWordForReply =>
      _setting.get(SettingBoxKey.banWordForReply, defaultValue: '');

  static String get banWordForZone =>
      _setting.get(SettingBoxKey.banWordForZone, defaultValue: '');

  static bool get appRcmd =>
      _setting.get(SettingBoxKey.appRcmd, defaultValue: true);

  /// 首页推荐来源。新键优先，旧版本只存了 [appRcmd] 布尔值，按原语义映射。
  static RcmdSource get rcmdSource {
    final index = _setting.get(
      SettingBoxKey.rcmdSource,
      defaultValue: -1,
    );
    if (index >= 0 && index < RcmdSource.values.length) {
      return RcmdSource.values[index];
    }
    return appRcmd ? RcmdSource.app : RcmdSource.web;
  }

  static String get systemProxyHost =>
      _setting.get(SettingBoxKey.systemProxyHost, defaultValue: '');

  static String get systemProxyPort =>
      _setting.get(SettingBoxKey.systemProxyPort, defaultValue: '');

  static DynamicsTabType get defaultDynamicType =>
      DynamicsTabType.values[defaultDynamicTypeIndex];

  static int get defaultDynamicTypeIndex => _setting.get(
    SettingBoxKey.defaultDynamicType,
    defaultValue: DynamicsTabType.all.index,
  );

  static bool get showDynInteraction =>
      _setting.get(SettingBoxKey.showDynInteraction, defaultValue: true);

  static double get blockLimit => (_setting.get(
    SettingBoxKey.blockLimit,
    defaultValue: 0.0,
  ) as num).toDouble();

  static double get refreshDragPercentage => (_setting.get(
    SettingBoxKey.refreshDragPercentage,
    defaultValue: 0.25,
  ) as num).toDouble();

  static double get refreshDisplacement => (_setting.get(
    SettingBoxKey.refreshDisplacement,
    defaultValue: PlatformUtils.isMobile ? 20.0 : 40.0,
  ) as num).toDouble();

  static String get blockUserID {
    String? blockUserID = _setting.get(SettingBoxKey.blockUserID);
    if (blockUserID == null || blockUserID.isEmpty) {
      blockUserID = Digest(
        List.generate(16, (_) => Utils.random.nextInt(256)),
      ).toString();
      _setting.put(SettingBoxKey.blockUserID, blockUserID);
    }
    return blockUserID;
  }

  static bool get blockToast =>
      _setting.get(SettingBoxKey.blockToast, defaultValue: true);

  /// 手动拖动进度进入片段中间时也自动跳过；默认关闭，只在自然播放进入时跳过。
  static bool get blockSkipWhenSeekIntoSegment => _setting.get(
    SettingBoxKey.blockSkipWhenSeekIntoSegment,
    defaultValue: false,
  );

  static String get blockServer => _setting.get(
    SettingBoxKey.blockServer,
    defaultValue: HttpString.sponsorBlockBaseUrl,
  );

  static bool get blockTrack =>
      _setting.get(SettingBoxKey.blockTrack, defaultValue: !kDebugMode);

  static bool get checkDynamic =>
      _setting.get(SettingBoxKey.checkDynamic, defaultValue: true);

  static int get dynamicPeriod =>
      _setting.get(SettingBoxKey.dynamicPeriod, defaultValue: 5);

  static FlexSchemeVariant get schemeVariant =>
      FlexSchemeVariant.values[_setting.get(
        SettingBoxKey.schemeVariant,
        defaultValue: FlexSchemeVariant.material3Legacy.index,
      )];

  static double get danmakuFontScaleFS => (_setting.get(
    SettingBoxKey.danmakuFontScaleFS,
    defaultValue: PlatformUtils.isMobile ? 1.2 : 1.7,
  ) as num).toDouble();

  static bool get danmakuMassiveMode =>
      _setting.get(SettingBoxKey.danmakuMassiveMode, defaultValue: false);

  static bool get danmakuFixedV =>
      _setting.get(SettingBoxKey.danmakuFixedV, defaultValue: false);

  static bool get danmakuStatic2Scroll =>
      _setting.get(SettingBoxKey.danmakuStatic2Scroll, defaultValue: false);

  static double get subtitleFontScale => (_setting.get(
    SettingBoxKey.subtitleFontScale,
    defaultValue: 1.0,
  ) as num).toDouble();

  static double get subtitleFontScaleFS => (_setting.get(
    SettingBoxKey.subtitleFontScaleFS,
    defaultValue: 1.5,
  ) as num).toDouble();

  static bool get showViewPoints =>
      _setting.get(SettingBoxKey.showViewPoints, defaultValue: true);

  static bool get showRelatedVideo =>
      _setting.get(SettingBoxKey.showRelatedVideo, defaultValue: true);

  static bool get showVideoReply =>
      _setting.get(SettingBoxKey.showVideoReply, defaultValue: true);

  static bool get showBangumiReply =>
      _setting.get(SettingBoxKey.showBangumiReply, defaultValue: true);

  static bool get alwaysExpandIntroPanel =>
      _setting.get(SettingBoxKey.alwaysExpandIntroPanel, defaultValue: false);

  static bool get expandIntroPanelH =>
      _setting.get(SettingBoxKey.expandIntroPanelH, defaultValue: false);

  static bool get horizontalSeasonPanel => _setting.get(
    SettingBoxKey.horizontalSeasonPanel,
    defaultValue: horizontalScreen,
  );

  static bool get horizontalMemberPage => _setting.get(
    SettingBoxKey.horizontalMemberPage,
    defaultValue: horizontalScreen,
  );

  static int? get replyLengthLimit {
    int length = _setting.get(SettingBoxKey.replyLengthLimit, defaultValue: 6);
    if (length <= 0) {
      return null;
    }
    return length;
  }

  static int get defaultPicQa =>
      _setting.get(SettingBoxKey.defaultPicQa, defaultValue: 10);

  static double get danmakuLineHeight => (_setting.get(
    SettingBoxKey.danmakuLineHeight,
    defaultValue: 1.6,
  ) as num).toDouble();

  static bool get showArgueMsg =>
      _setting.get(SettingBoxKey.showArgueMsg, defaultValue: true);

  static bool get reverseFromFirst =>
      _setting.get(SettingBoxKey.reverseFromFirst, defaultValue: true);

  static int get subtitlePaddingH =>
      _setting.get(SettingBoxKey.subtitlePaddingH, defaultValue: 24);

  static int get subtitlePaddingB =>
      _setting.get(SettingBoxKey.subtitlePaddingB, defaultValue: 24);

  static double get subtitleBgOpacity => (_setting.get(
    SettingBoxKey.subtitleBgOpacity,
    defaultValue: 0.67,
  ) as num).toDouble();

  static double get subtitleStrokeWidth => (_setting.get(
    SettingBoxKey.subtitleStrokeWidth,
    defaultValue: 2.0,
  ) as num).toDouble();

  static int get subtitleFontWeight =>
      _setting.get(SettingBoxKey.subtitleFontWeight, defaultValue: 5);

  static bool get badCertificateCallback =>
      _setting.get(SettingBoxKey.badCertificateCallback, defaultValue: false);

  static bool get continuePlayingPart =>
      _setting.get(SettingBoxKey.continuePlayingPart, defaultValue: true);

  static bool get cdnSpeedTest =>
      _setting.get(SettingBoxKey.cdnSpeedTest, defaultValue: true);

  static bool get autoUpdate =>
      _setting.get(SettingBoxKey.autoUpdate, defaultValue: true);

  static bool get horizontalPreview =>
      _setting.get(SettingBoxKey.horizontalPreview, defaultValue: false);

  static bool get openInBrowser =>
      _setting.get(SettingBoxKey.openInBrowser, defaultValue: false);

  static bool get sealAutoStart =>
      _setting.get(SettingBoxKey.sealAutoStart, defaultValue: false);

  /// When true, attach logged-in Bilibili cookies to Seal delegate (protocol v2).
  static bool get sealCookiePassthrough =>
      _setting.get(SettingBoxKey.sealCookiePassthrough, defaultValue: true);

  static bool get sealCookieRemember =>
      _setting.get(SettingBoxKey.sealCookieRemember, defaultValue: false);

  /// Remembered mid for Seal cookie account; 0 = none.
  static int get sealCookieRememberMid {
    final v = _setting.get(
      SettingBoxKey.sealCookieRememberMid,
      defaultValue: 0,
    );
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }

  static bool get sealCookieAlwaysAsk =>
      _setting.get(SettingBoxKey.sealCookieAlwaysAsk, defaultValue: false);

  static Future<void> setSealCookieRemember({
    required bool remember,
    int mid = 0,
  }) async {
    await _setting.put(SettingBoxKey.sealCookieRemember, remember);
    await _setting.put(
      SettingBoxKey.sealCookieRememberMid,
      remember ? mid : 0,
    );
  }

  static Future<void> clearSealCookieRemember() =>
      setSealCookieRemember(remember: false, mid: 0);

  /// Opt-in: when downloading via Seal, strip SponsorBlock-marked ad ranges.
  static bool get stripMarkedSegmentsEnabled => _setting.get(
    SettingBoxKey.stripMarkedSegmentsEnabled,
    defaultValue: false,
  );

  /// Default strip categories (SegmentType.name). Never includes poi_highlight.
  static Set<String> get stripSegmentCategories {
    final raw = _setting.get(SettingBoxKey.stripSegmentCategories);
    if (raw is List && raw.isNotEmpty) {
      return {
        for (final e in raw)
          if (e is String && e.isNotEmpty && e != 'poi_highlight') e,
      };
    }
    return const {'sponsor', 'selfpromo'};
  }

  /// Min segment length for strip (ms). Defaults from blockLimit (seconds).
  static int get stripMinSegmentMs {
    final stored = _setting.get(SettingBoxKey.stripMinSegmentMs);
    if (stored is int && stored > 0) return stored;
    final fromLimit = (blockLimit * 1000).round();
    return fromLimit > 0 ? fromLimit : 1000;
  }

  static bool get stripAlwaysAskCategories => _setting.get(
    SettingBoxKey.stripAlwaysAskCategories,
    defaultValue: false,
  );

  static Future<void> setStripSegmentCategories(Set<String> categories) async {
    final cleaned = {
      for (final e in categories)
        if (e.isNotEmpty && e != 'poi_highlight') e,
    };
    await _setting.put(
      SettingBoxKey.stripSegmentCategories,
      cleaned.toList(growable: false),
    );
  }

  static Future<void> setStripMinSegmentMs(int ms) async {
    final v = ms < 0 ? 0 : ms;
    await _setting.put(SettingBoxKey.stripMinSegmentMs, v);
  }

  static bool get savedRcmdTip =>
      _setting.get(SettingBoxKey.savedRcmdTip, defaultValue: true);

  static bool get showVipDanmaku =>
      _setting.get(SettingBoxKey.showVipDanmaku, defaultValue: true);

  static bool get mergeDanmaku =>
      _setting.get(SettingBoxKey.mergeDanmaku, defaultValue: false);

  static bool get showHotRcmd =>
      _setting.get(SettingBoxKey.showHotRcmd, defaultValue: false);

  static String get audioNormalization =>
      _setting.get(SettingBoxKey.audioNormalization, defaultValue: '0');

  static String get fallbackNormalization =>
      _setting.get(SettingBoxKey.fallbackNormalization, defaultValue: '0');

  static SuperResolutionType get superResolutionType {
    SuperResolutionType? superResolutionType;
    final index = _setting.get(SettingBoxKey.superResolutionType);
    if (index != null) {
      superResolutionType = SuperResolutionType.values.elementAtOrNull(index);
    }
    return superResolutionType ?? SuperResolutionType.disable;
  }

  static bool get preInitPlayer =>
      _setting.get(SettingBoxKey.preInitPlayer, defaultValue: false);

  static bool get mainTabBarView =>
      _setting.get(SettingBoxKey.mainTabBarView, defaultValue: false);

  static bool get searchSuggestion =>
      _setting.get(SettingBoxKey.searchSuggestion, defaultValue: true);

  static bool get showDecorate =>
      _setting.get(SettingBoxKey.showDecorate, defaultValue: true);

  static bool get showMedal =>
      _setting.get(SettingBoxKey.showMedal, defaultValue: true);

  static bool get enableLivePhoto =>
      _setting.get(SettingBoxKey.enableLivePhoto, defaultValue: true);

  static bool get showSeekPreview =>
      _setting.get(SettingBoxKey.showSeekPreview, defaultValue: true);

  static bool get showDmChart =>
      _setting.get(SettingBoxKey.showDmChart, defaultValue: false);

  /// 高能进度条数据来源；兼容旧的布尔开关 `showDmChart`。
  /// 允许与其他应用同时播放（Android 不因竞品 GAIN 抢焦点而暂停，
  /// iOS 使用 mixWithOthers 类别）。
  static bool get mixWithOthers =>
      _setting.get(SettingBoxKey.mixWithOthers, defaultValue: false);

  static DmChartSource get dmChartSource {
    final index = _setting.get(SettingBoxKey.dmChartSource);
    if (index is int &&
        index >= 0 &&
        index < DmChartSource.values.length) {
      return DmChartSource.values[index];
    }
    return showDmChart
        ? DmChartSource.officialFirst
        : DmChartSource.disabled;
  }

  static bool get enableCommAntifraud =>
      _setting.get(SettingBoxKey.enableCommAntifraud, defaultValue: false);

  static bool get biliSendCommAntifraud =>
      Platform.isAndroid &&
      _setting.get(SettingBoxKey.biliSendCommAntifraud, defaultValue: false);

  static bool get enableCreateDynAntifraud =>
      _setting.get(SettingBoxKey.enableCreateDynAntifraud, defaultValue: false);

  static bool get coinWithLike =>
      _setting.get(SettingBoxKey.coinWithLike, defaultValue: false);

  static bool get isPureBlackTheme =>
      _setting.get(SettingBoxKey.isPureBlackTheme, defaultValue: false);

  static bool get antiGoodsDyn =>
      _setting.get(SettingBoxKey.antiGoodsDyn, defaultValue: false);

  static bool get antiGoodsReply =>
      _setting.get(SettingBoxKey.antiGoodsReply, defaultValue: false);

  static bool get expandDynLivePanel =>
      _setting.get(SettingBoxKey.expandDynLivePanel, defaultValue: false);

  static bool get slideDismissReplyPage => _setting.get(
    SettingBoxKey.slideDismissReplyPage,
    defaultValue: Platform.isIOS,
  );

  static bool get showFSActionItem =>
      _setting.get(SettingBoxKey.showFSActionItem, defaultValue: true);

  static bool get enableShrinkVideoSize =>
      _setting.get(SettingBoxKey.enableShrinkVideoSize, defaultValue: true);

  static bool get showDynActionBar =>
      _setting.get(SettingBoxKey.showDynActionBar, defaultValue: true);

  static bool get darkVideoPage =>
      _setting.get(SettingBoxKey.darkVideoPage, defaultValue: false);

  static bool get enableSlideVolumeBrightness => _setting.get(
    SettingBoxKey.enableSlideVolumeBrightness,
    defaultValue: true,
  );

  static bool get enableScrollVolume =>
      _setting.get(SettingBoxKey.enableScrollVolume, defaultValue: true);

  static bool get enableSlideFS =>
      _setting.get(SettingBoxKey.enableSlideFS, defaultValue: true);

  static int get retryCount =>
      _setting.get(SettingBoxKey.retryCount, defaultValue: 2);

  static int get retryDelay =>
      _setting.get(SettingBoxKey.retryDelay, defaultValue: 500);

  static int get liveQuality => _setting.get(
    SettingBoxKey.liveQuality,
    defaultValue: LiveQuality.origin.code,
  );

  static int get liveQualityCellular => _setting.get(
    SettingBoxKey.liveQualityCellular,
    defaultValue: LiveQuality.superHD.code,
  );

  static FontWeight get appFontWeight {
    // TODO: remove next 2 version
    const appFontWeightV1 = 'appFontWeight';
    final int? valV1 = _setting.get(appFontWeightV1);
    if (valV1 != null) {
      _setting.delete(appFontWeightV1);
      if (valV1 == -1) {
        return .normal;
      } else {
        _setting.put(SettingBoxKey.appFontWeightV2, valV1);
        return .values[valV1];
      }
    }

    final int? val = _setting.get(SettingBoxKey.appFontWeightV2);
    if (val == null) {
      return .normal;
    }
    return .values[val];
  }

  static bool get enableDragSubtitle =>
      _setting.get(SettingBoxKey.enableDragSubtitle, defaultValue: false);

  static int get fastForBackwardDuration =>
      _setting.get(SettingBoxKey.fastForBackwardDuration, defaultValue: 10);

  /// Per-UP opening-screen skip duration in seconds, keyed by owner mid.
  /// Values carry at most two decimal places; 0 / absent means disabled.
  /// Normalizes both MMKV (int keys) and settings-sync import (string keys).
  static Map<int, double> get upIntroSkipDuration {
    final raw = _setting.get(SettingBoxKey.upIntroSkipDuration);
    if (raw is! Map || raw.isEmpty) return <int, double>{};
    final result = <int, double>{};
    for (final MapEntry(:key, :value) in raw.entries) {
      final mid = int.tryParse('$key');
      if (mid == null || value is! num || value <= 0) continue;
      result[mid] = (value * 100).round() / 100;
    }
    return result;
  }

  static double upIntroSkipSeconds(int mid) => upIntroSkipDuration[mid] ?? 0;

  static Future<void> setUpIntroSkipSeconds(int mid, double seconds) async {
    final map = upIntroSkipDuration;
    if (seconds <= 0) {
      map.remove(mid);
    } else {
      map[mid] = (seconds * 100).round() / 100;
    }
    // Store string keys so the map survives JSON settings export; the getter
    // still reads legacy int-keyed values from MMKV.
    await _setting.put(
      SettingBoxKey.upIntroSkipDuration,
      {
        for (final MapEntry(key: int key, value: double value) in map.entries)
          '$key': value,
      },
    );
  }

  /// 搜索结果本地过滤：包含词 / 排除词（换行分隔，按字面包含匹配）。
  static List<String> get searchFilterInclude => _searchKeywordList(
    SettingBoxKey.searchFilterInclude,
  );

  static List<String> get searchFilterExclude => _searchKeywordList(
    SettingBoxKey.searchFilterExclude,
  );

  static List<String> _searchKeywordList(String key) {
    final raw = _setting.get(key, defaultValue: '');
    if (raw is! String || raw.isEmpty) return const [];
    return raw
        .split('\n')
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  static bool get recordSearchHistory =>
      _setting.get(SettingBoxKey.recordSearchHistory, defaultValue: true);

  static String get webdavUri =>
      _setting.get(SettingBoxKey.webdavUri, defaultValue: '');

  static String get webdavUsername =>
      _setting.get(SettingBoxKey.webdavUsername, defaultValue: '');

  static String get webdavPassword =>
      SettingSecretStore.read(SettingBoxKey.webdavPassword) ??
      _setting.get(SettingBoxKey.webdavPassword, defaultValue: '');

  static String get webdavDirectory =>
      _setting.get(SettingBoxKey.webdavDirectory, defaultValue: '/');

  static bool get showPgcTimeline =>
      _setting.get(SettingBoxKey.showPgcTimeline, defaultValue: true);

  static num get maxCacheSize =>
      _setting.get(SettingBoxKey.maxCacheSize) ?? 1 << 30;

  static bool get optTabletNav =>
      _setting.get(SettingBoxKey.optTabletNav, defaultValue: true);

  static bool get horizontalScreen {
    bool? horizontalScreen = _setting.get(SettingBoxKey.horizontalScreen);
    if (horizontalScreen == null) {
      final isTablet = DeviceUtils.isTablet;
      _setting.put(SettingBoxKey.horizontalScreen, isTablet);
      return isTablet;
    }
    return horizontalScreen;
  }

  static String get banWordForDyn =>
      _setting.get(SettingBoxKey.banWordForDyn, defaultValue: '');

  /// 解析关键词存储串，返回列表项。
  /// 支持旧格式（`|` 分隔）与新格式（换行分隔）。
  static List<String> parseBanWordItems(String stored) {
    if (stored.isEmpty) return const [];
    // 不含换行但含 `|`：可能是旧格式的多关键词，也可能是用户手写的一条正则
    if (!stored.contains('\n') && stored.contains('|')) {
      final parts = stored
          .split('|')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (parts.length > 1) {
        final hasComplexRegex = parts.any(
          (p) =>
              p.contains('(') ||
              p.contains('[') ||
              p.contains('{') ||
              p.contains('\\') ||
              p.contains('^') ||
              p.contains(r'$'),
        );
        // 含正则语法时整串视作一条正则，不拆
        if (hasComplexRegex) return [stored];
      } else {
        return [stored];
      }
      return parts;
    }
    return stored
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  /// 逐项编译关键词为独立正则，命中任一即过滤。
  /// 单项非法时只跳过该项，不影响同列表其他项。
  static List<RegExp> compileBanWord(String stored) {
    final rules = <RegExp>[];
    for (final item in parseBanWordItems(stored)) {
      try {
        rules.add(RegExp(item, caseSensitive: false));
      } on FormatException catch (e) {
        debugPrint('Invalid ban word pattern ignored: $item ($e)');
      }
    }
    return rules;
  }

  /// 单项是否可以编译为正则，与 [compileBanWord] 使用同一套选项。
  static bool isBanWordPatternValid(String pattern) {
    try {
      RegExp(pattern, caseSensitive: false);
      return true;
    } on FormatException {
      return false;
    }
  }


  static bool get enableLog =>
      _setting.get(SettingBoxKey.enableLog, defaultValue: true);

  static bool get disableAudioCDN =>
      _setting.get(SettingBoxKey.disableAudioCDN, defaultValue: false);

  static int get minDurationForRcmd =>
      _setting.get(SettingBoxKey.minDurationForRcmd, defaultValue: 0);

  static int get minPlayForRcmd =>
      _setting.get(SettingBoxKey.minPlayForRcmd, defaultValue: 0);

  static int get minLikeRatioForRecommend =>
      _setting.get(SettingBoxKey.minLikeRatioForRecommend, defaultValue: 0);

  static bool get exemptFilterForFollowed =>
      _setting.get(SettingBoxKey.exemptFilterForFollowed, defaultValue: true);

  static bool get applyFilterToRelatedVideos => _setting.get(
    SettingBoxKey.applyFilterToRelatedVideos,
    defaultValue: true,
  );

  static bool get applyFilterToHotVideos => _setting.get(
    SettingBoxKey.applyFilterToHotVideos,
    defaultValue: false,
  );

  static bool get applyFilterToRankVideos => _setting.get(
    SettingBoxKey.applyFilterToRankVideos,
    defaultValue: false,
  );

  static bool get applyFilterToSearch => _setting.get(
    SettingBoxKey.applyFilterToSearch,
    defaultValue: false,
  );

  static bool get showRcmdReason =>
      _setting.get(SettingBoxKey.showRcmdReason, defaultValue: true);

  static bool get removeBlockedDyn =>
      _setting.get(SettingBoxKey.removeBlockedDyn, defaultValue: false);

  static bool get removeOnlyFansVideoDyn => _setting.get(
    SettingBoxKey.removeOnlyFansVideoDyn,
    defaultValue: false,
  );

  /// 评论过滤：低于该等级的用户评论被隐藏，0 表示不过滤。
  static int get replyMinLevel =>
      _setting.get(SettingBoxKey.replyMinLevel, defaultValue: 0);

  static bool get keepUpLikeReply =>
      _setting.get(SettingBoxKey.keepUpLikeReply, defaultValue: false);

  static bool get keepUpReplyReply =>
      _setting.get(SettingBoxKey.keepUpReplyReply, defaultValue: false);

  static bool get keepUpTopReply =>
      _setting.get(SettingBoxKey.keepUpTopReply, defaultValue: false);

  static bool get autoOpenClipboardVideoLink => _setting.get(
    SettingBoxKey.autoOpenClipboardVideoLink,
    defaultValue: false,
  );

  static bool get enableBackgroundPlay =>
      _setting.get(SettingBoxKey.enableBackgroundPlay, defaultValue: true);

  static bool get disableLikeMsg =>
      _setting.get(SettingBoxKey.disableLikeMsg, defaultValue: false);

  static bool get enableWordRe =>
      _setting.get(SettingBoxKey.enableWordRe, defaultValue: false);

  static bool get autoExitFullscreen =>
      _setting.get(SettingBoxKey.enableAutoExit, defaultValue: true);

  static bool get autoPlayEnable =>
      _setting.get(SettingBoxKey.autoPlayEnable, defaultValue: false);

  static bool get pipNoDanmaku =>
      _setting.get(SettingBoxKey.pipNoDanmaku, defaultValue: false);

  static bool get enableVerticalExpand =>
      _setting.get(SettingBoxKey.enableVerticalExpand, defaultValue: false);

  static double get defaultTextScale => (_setting.get(
    SettingBoxKey.defaultTextScale,
    defaultValue: 1.0,
  ) as num).toDouble();

  static double get uiScale => (_setting.get(
    SettingBoxKey.uiScale,
    defaultValue: 1.0,
  ) as num).toDouble();

  static bool get dynamicsWaterfallFlow => _setting.get(
    SettingBoxKey.dynamicsWaterfallFlow,
    defaultValue: horizontalScreen,
  );

  static bool get hideTopBar => _setting.get(
    SettingBoxKey.hideTopBar,
    defaultValue: PlatformUtils.isMobile,
  );

  static bool get hideBottomBar => _setting.get(
    SettingBoxKey.hideBottomBar,
    defaultValue: PlatformUtils.isMobile,
  );

  static BarHideType get barHideType =>
      BarHideType.values[_setting.get(
        SettingBoxKey.barHideType,
        defaultValue: BarHideType.sync.index,
      )];

  static bool get enableSearchWord =>
      _setting.get(SettingBoxKey.enableSearchWord, defaultValue: false);

  static bool get useSideBar =>
      _setting.get(SettingBoxKey.useSideBar, defaultValue: false);

  static bool get hideSideBarLabel =>
      _setting.get(SettingBoxKey.hideSideBarLabel, defaultValue: false);

  static bool get dynamicsShowAllFollowedUp => _setting.get(
    SettingBoxKey.dynamicsShowAllFollowedUp,
    defaultValue: false,
  );

  static bool get enableShowDanmaku =>
      _setting.get(SettingBoxKey.enableShowDanmaku, defaultValue: true);

  static bool get enableShowLiveDanmaku =>
      _setting.get(SettingBoxKey.enableShowLiveDanmaku, defaultValue: true);

  static bool get enableQuickFav =>
      _setting.get(SettingBoxKey.enableQuickFav, defaultValue: false);

  static bool get p1080 =>
      _setting.get(SettingBoxKey.p1080, defaultValue: true);

  static int get customColor =>
      _setting.get(SettingBoxKey.customColor, defaultValue: 0);

  static bool get dynamicColor =>
      !Platform.isIOS &&
      _setting.get(SettingBoxKey.dynamicColor, defaultValue: true);

  static bool get enableSystemProxy =>
      _setting.get(SettingBoxKey.enableSystemProxy, defaultValue: false);

  /// When true (default), skip manual HTTP proxy while Clash Meta VPN is routing.
  static bool get clashAutoAdapt =>
      _setting.get(SettingBoxKey.clashAutoAdapt, defaultValue: true);

  static bool get enableHttp2 =>
      _setting.get(SettingBoxKey.enableHttp2, defaultValue: false);

  static ReplySortType get replySortType =>
      ReplySortType.values[_setting.get(
        SettingBoxKey.replySortType,
        defaultValue: ReplySortType.hot.index,
      )];

  /// 楼中楼排序：未设置（或值越界）时跟随主楼设置。
  static ReplySortType get reply2SortType {
    final index = _setting.get(SettingBoxKey.reply2SortType);
    if (index is int && index >= 0 && index < ReplySortType.values.length) {
      return ReplySortType.values[index];
    }
    return replySortType;
  }

  static bool get reply2SortFollowsMain =>
      _setting.get(SettingBoxKey.reply2SortType) == null;

  static Future<void> removeSetting(String key) => _setting.delete(key);

  static DynamicBadgeMode get dynamicBadgeMode =>
      DynamicBadgeMode.values[_setting.get(
        SettingBoxKey.dynamicBadgeMode,
        defaultValue: DynamicBadgeMode.number.index,
      )];

  static bool get enableMYBar =>
      _setting.get(SettingBoxKey.enableMYBar, defaultValue: true);

  static Transition get pageTransition =>
      Transition.values[_setting.get(
        SettingBoxKey.pageTransition,
        defaultValue: Transition.native.index,
      )];

  static bool get enableQuickDouble =>
      _setting.get(SettingBoxKey.enableQuickDouble, defaultValue: true);

  static bool get fullScreenGestureReverse =>
      _setting.get(SettingBoxKey.fullScreenGestureReverse, defaultValue: false);

  static bool get autoPiP =>
      _setting.get(SettingBoxKey.autoPiP, defaultValue: false);

  static bool get enableSponsorBlock =>
      _setting.get(SettingBoxKey.enableSponsorBlock, defaultValue: false);

  static bool get enableHA =>
      _setting.get(SettingBoxKey.enableHA, defaultValue: true);

  static Set<int> get danmakuBlockType => Set<int>.from(
    _setting.get(SettingBoxKey.danmakuBlockType, defaultValue: const <int>{}),
  );

  static int get danmakuWeight =>
      _setting.get(SettingBoxKey.danmakuWeight, defaultValue: 0);

  static double get danmakuShowArea => (_setting.get(
    SettingBoxKey.danmakuShowArea,
    defaultValue: 0.5,
  ) as num).toDouble();

  static double get danmakuOpacity => (_setting.get(
    SettingBoxKey.danmakuOpacity,
    defaultValue: 1.0,
  ) as num).toDouble();

  static double get danmakuFontScale => (_setting.get(
    SettingBoxKey.danmakuFontScale,
    defaultValue: PlatformUtils.isMobile ? 1.0 : 1.4,
  ) as num).toDouble();

  static double get danmakuDuration => (_setting.get(
    SettingBoxKey.danmakuDuration,
    defaultValue: 7.0,
  ) as num).toDouble();

  static double get danmakuStaticDuration => (_setting.get(
    SettingBoxKey.danmakuStaticDuration,
    defaultValue: 4.0,
  ) as num).toDouble();

  static double get danmakuStrokeWidth => (_setting.get(
    SettingBoxKey.danmakuStrokeWidth,
    defaultValue: PlatformUtils.isMobile ? 1.5 : 2.5,
  ) as num).toDouble();

  static int get danmakuFontWeight => _setting.get(
    SettingBoxKey.danmakuFontWeight,
    defaultValue: PlatformUtils.isMobile ? 5 : 6,
  );

  static bool get enableLongShowControl =>
      _setting.get(SettingBoxKey.enableLongShowControl, defaultValue: false);

  static double get bufferSize => (_setting.get(
    SettingBoxKey.bufferSize,
    defaultValue: 4.0,
  ) as num).toDouble();

  static double get bufferSec => (_setting.get(
    SettingBoxKey.bufferSec,
    defaultValue: 16.0,
  ) as num).toDouble();

  /// 直播流前向缓冲区大小（MB），0 表示跟随 [bufferSize] 的两倍
  static double get liveBufferSize =>
      _setting.get(SettingBoxKey.liveBufferSize, defaultValue: 0.0);

  /// 直播流缓冲时长上限（s），0 表示不限制
  static double get liveBufferSec =>
      _setting.get(SettingBoxKey.liveBufferSec, defaultValue: 0.0);

  static Map<String, String> initBuffer([double playbackSpeed = 1.0]) {
    final bufSec = Pref.bufferSec * playbackSpeed;
    final bufSiz = (Pref.bufferSize * 0x100000).toStringAsFixed(0);
    return {
      'cache': 'yes',
      'cache-secs': bufSec.toStringAsFixed(3),
      'demuxer-hysteresis-secs': (bufSec / 1.5).toStringAsFixed(3),
      'demuxer-max-bytes': bufSiz,
      'demuxer-max-back-bytes': bufSiz,
    };
  }

  static Map<String, String> initLiveBuffer() {
    final liveBufMb = liveBufferSize;
    final effectiveSizeMb = liveBufMb > 0 ? liveBufMb : bufferSize * 2;
    final buffer = {
      'cache': 'yes',
      'demuxer-max-bytes': (effectiveSizeMb * 0x100000).toStringAsFixed(0),
      'demuxer-max-back-bytes': '0',
    };
    final sec = Pref.liveBufferSec;
    if (sec > 0) {
      buffer['cache-secs'] = sec.toStringAsFixed(3);
      buffer['demuxer-hysteresis-secs'] = (sec / 1.5).toStringAsFixed(3);
    }
    return buffer;
  }

  static String get audioOutput => _setting.get(
    SettingBoxKey.audioOutput,
    defaultValue: AudioOutput.defaultValue,
  );

  static bool get enableAi =>
      _setting.get(SettingBoxKey.enableAi, defaultValue: false);

  static bool get enableOnlineTotal =>
      _setting.get(SettingBoxKey.enableOnlineTotal, defaultValue: false);

  static bool get autoEnterFullScreen =>
      _setting.get(SettingBoxKey.enableAutoEnter, defaultValue: false);

  static bool get enableAutoLongPressSpeed =>
      _setting.get(SettingBoxKey.enableAutoLongPressSpeed, defaultValue: false);

  static double get playSpeedDefault => (_video.get(
    VideoBoxKey.playSpeedDefault,
    defaultValue: 1.0,
  ) as num).toDouble();

  static double get longPressSpeedDefault => (_video.get(
    VideoBoxKey.longPressSpeedDefault,
    defaultValue: 3.0,
  ) as num).toDouble();

  static double get longPressSpeedGain => (_video.get(
    VideoBoxKey.longPressSpeedGain,
    defaultValue: LongPressSpeedFormulaDefaults.gain,
  ) as num).toDouble();

  static LongPressSpeedFormula get longPressSpeedFormula =>
      LongPressSpeedFormula.fromIndex(
        _video.get(
          VideoBoxKey.longPressSpeedFormula,
          defaultValue: LongPressSpeedFormula.multiply.index,
        ),
      );

  static String get longPressSpeedCustomFormula => _video.get(
    VideoBoxKey.longPressSpeedCustomFormula,
    defaultValue: LongPressSpeedFormulaDefaults.customFormula,
  );

  static bool get defaultShowComment =>
      _setting.get(SettingBoxKey.defaultShowComment, defaultValue: false);

  static bool get enableTrending =>
      _setting.get(SettingBoxKey.enableHotKey, defaultValue: true);

  static bool get enableSearchRcmd =>
      _setting.get(SettingBoxKey.enableSearchRcmd, defaultValue: true);

  static bool get enableSaveLastData =>
      _setting.get(SettingBoxKey.enableSaveLastData, defaultValue: true);

  static double get defaultToastOp =>
      _setting.get(SettingBoxKey.defaultToastOp, defaultValue: 1.0);

  static PlayRepeat get playRepeat =>
      PlayRepeat.values[_video.get(
        VideoBoxKey.playRepeat,
        defaultValue: PlayRepeat.pause.index,
      )];

  static int get cacheVideoFit =>
      _video.get(VideoBoxKey.cacheVideoFit, defaultValue: 1);

  static bool get continuePlayInBackground =>
      _setting.get(SettingBoxKey.continuePlayInBackground, defaultValue: false);

  static bool get directExitOnBack =>
      _setting.get(SettingBoxKey.directExitOnBack, defaultValue: false);

  static bool get historyPause =>
      _localCache.get(LocalCacheKey.historyPause, defaultValue: false);

  static int? get quickFavId => _setting.get(SettingBoxKey.quickFavId);

  static bool get tempPlayerConf =>
      _setting.get(SettingBoxKey.tempPlayerConf, defaultValue: false);

  static Color? get reduceLuxColor {
    final int? color = _setting.get(SettingBoxKey.reduceLuxColor);
    if (color != null && color != 0xFFFFFFFF) {
      return Color(color);
    }
    return null;
  }

  static bool get showFsScreenshotBtn =>
      _setting.get(SettingBoxKey.showFsScreenshotBtn, defaultValue: true);

  static bool get showFsLockBtn =>
      _setting.get(SettingBoxKey.showFsLockBtn, defaultValue: true);

  static bool get silentDownImg =>
      _setting.get(SettingBoxKey.silentDownImg, defaultValue: false);

  static String get buvid => BuvidStore.buvid;

  static bool get showMemberShop =>
      _setting.get(SettingBoxKey.showMemberShop, defaultValue: false);

  static SuperChatTimeType get superChatTimeType =>
      SuperChatTimeType.values[_setting.get(
        SettingBoxKey.superChatTimeType,
        defaultValue: SuperChatTimeType.whenPersist.index,
      )];

  static SuperChatType get superChatType =>
      SuperChatType.values[_setting.get(
        SettingBoxKey.superChatType,
        defaultValue: SuperChatType.valid.index,
      )];

  static double get fullScreenSCWidth => (_setting.get(
    SettingBoxKey.fullScreenSCWidth,
    defaultValue: kFullScreenSCWidth,
  ) as num).toDouble();

  static bool get enableFullScreenSC =>
      _setting.get(SettingBoxKey.enableFullScreenSC, defaultValue: true);

  static double get fullScreenSCOpacity =>
      _setting.get(SettingBoxKey.fullScreenSCOpacity, defaultValue: 1.0);

  static double get fullScreenSCScale =>
      _setting.get(SettingBoxKey.fullScreenSCScale, defaultValue: 1.0);

  static bool get minimizeOnExit =>
      _setting.get(SettingBoxKey.minimizeOnExit, defaultValue: true);

  static Size get windowSize {
    final List<double>? size = (_setting.get(SettingBoxKey.windowSize) as List?)
        ?.fromCast<double>();
    return size == null ? const Size(1180.0, 720.0) : Size(size[0], size[1]);
  }

  static List<double>? get windowPosition =>
      (_setting.get(SettingBoxKey.windowPosition) as List?)?.fromCast<double>();

  static bool get isWindowMaximized =>
      _setting.get(SettingBoxKey.isWindowMaximized, defaultValue: false);

  static bool get keyboardControl =>
      _setting.get(SettingBoxKey.keyboardControl, defaultValue: true);

  static bool get pauseOnMinimize =>
      _setting.get(SettingBoxKey.pauseOnMinimize, defaultValue: false);

  static bool get showWindowTitleBar =>
      _setting.get(SettingBoxKey.showWindowTitleBar, defaultValue: true);

  static double get desktopVolume =>
      _setting.get(SettingBoxKey.desktopVolume, defaultValue: 1.0);

  static SkipType get pgcSkipType =>
      SkipType.values[_setting.get(SettingBoxKey.pgcSkipType) ??
          SkipType.skipOnce.index];

  static PlayRepeat get audioPlayMode =>
      PlayRepeat.values[_setting.get(SettingBoxKey.audioPlayMode) ??
          PlayRepeat.listOrder.index];

  static bool get enablePlayAll =>
      _setting.get(SettingBoxKey.enablePlayAll, defaultValue: true);

  static bool get enableTapDm =>
      _setting.get(SettingBoxKey.enableTapDm, defaultValue: true);

  static bool get showTrayIcon =>
      _setting.get(SettingBoxKey.showTrayIcon, defaultValue: true);

  static bool get setSystemBrightness =>
      _setting.get(SettingBoxKey.setSystemBrightness, defaultValue: false);

  static String? get downloadPath => _setting.get(SettingBoxKey.downloadPath);

  static String? get imageSavePath => _setting.get(SettingBoxKey.imageSavePath);

  static String? get liveCdnUrl => _setting.get(SettingBoxKey.liveCdnUrl);

  static bool get showBatteryLevel => _setting.get(
    SettingBoxKey.showBatteryLevel,
    defaultValue: PlatformUtils.isMobile,
  );

  static FollowOrderType get followOrderType =>
      FollowOrderType.values[_setting.get(
        SettingBoxKey.followOrderType,
        defaultValue: FollowOrderType.def.index,
      )];

  static set followOrderType(FollowOrderType type) =>
      _setting.put(SettingBoxKey.followOrderType, type.index);

  static bool get enableImgMenu =>
      _setting.get(SettingBoxKey.enableImgMenu, defaultValue: false);

  static bool get showDynDispute =>
      _setting.get(SettingBoxKey.showDynDispute, defaultValue: false);

  static double get touchSlopH => (_setting.get(
    SettingBoxKey.touchSlopH,
    defaultValue: deviceTouchSlop + 6.0,
  ) as num).toDouble();

  static bool get saveReply =>
      _setting.get(SettingBoxKey.saveReply, defaultValue: true);

  static bool get floatingNavBar =>
      _setting.get(SettingBoxKey.floatingNavBar, defaultValue: false);

  static bool get removeSafeArea =>
      _setting.get(SettingBoxKey.removeSafeArea, defaultValue: false);

  static int get angleDegrees =>
      _setting.get(SettingBoxKey.angleDegrees, defaultValue: 30);

  static double get playerVolume => // mobile
    (_setting.get(SettingBoxKey.playerVolume, defaultValue: 100.0) as num)
        .toDouble();

  static double get maxVolume => // desktop
    (_setting.get(SettingBoxKey.maxVolume, defaultValue: 2.0) as num)
        .toDouble();

  static List? get liveStream => _setting.get(SettingBoxKey.liveStream);

  static bool get enableDocProvider =>
      _setting.get(SettingBoxKey.enableDocProvider, defaultValue: false);

  static bool get enableEmoteTooltip =>
      _setting.get(SettingBoxKey.enableEmoteTooltip, defaultValue: false);

  static Set<MineTabType> get mineTabs =>
      (_setting.get(SettingBoxKey.mineTabs) as List?)
          ?.map<MineTabType>((index) => .values[index])
          .toSet() ??
      MineTabType.kDefault;

  static bool get blockAtOnlyReply =>
      _setting.get(SettingBoxKey.blockAtOnlyReply, defaultValue: false);

  static int? get blockReplyAtCount =>
      _setting.get(SettingBoxKey.blockReplyAtCount);

  static bool get filterIntro =>
      _setting.get(SettingBoxKey.filterIntro, defaultValue: false);

  static int get foldDepth =>
      _setting.get(SettingBoxKey.foldDepth, defaultValue: 0);

  static bool get showRefreshFAB =>
      _setting.get(SettingBoxKey.showRefreshFAB, defaultValue: true);

  static bool get cachePlayInfo =>
      _setting.get(SettingBoxKey.cachePlayInfo, defaultValue: true);

  static bool get autoWearMedal =>
      _setting.get(SettingBoxKey.autoWearMedal, defaultValue: false);
}


