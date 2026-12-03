import 'dart:async';
import 'dart:io';

import 'package:pili_plus/build_config.dart';
import 'package:pili_plus/common/constants.dart';
import 'package:pili_plus/common/widgets/back_detector.dart';
import 'package:pili_plus/common/widgets/custom_toast.dart';
import 'package:pili_plus/common/widgets/in_app_mini_player.dart';
import 'package:pili_plus/common/widgets/route_aware_mixin.dart';
import 'package:pili_plus/common/widgets/scale_app.dart';
import 'package:pili_plus/common/widgets/scroll_behavior.dart';
import 'package:pili_plus/http/init.dart';
import 'package:pili_plus/models/common/theme/theme_color_type.dart';
import 'package:pili_plus/pages/setting/pages/crash_report.dart';
import 'package:pili_plus/pages/video/seal_download_utils.dart';
import 'package:pili_plus/plugin/pl_player/utils/fullscreen.dart';
import 'package:pili_plus/router/app_pages.dart';
import 'package:pili_plus/services/account_service.dart';
import 'package:pili_plus/services/android_first_launch_permission_service.dart';
import 'package:pili_plus/services/crash/crash_breadcrumbs.dart';
import 'package:pili_plus/services/crash/crash_context.dart';
import 'package:pili_plus/services/crash/crash_report.dart';
import 'package:pili_plus/services/crash/crash_report_handler.dart';
import 'package:pili_plus/services/crash/crash_reporter.dart';
import 'package:pili_plus/services/download/download_service.dart';
import 'package:pili_plus/services/first_launch_improvements_guide_service.dart';
import 'package:pili_plus/services/first_launch_oss_notice_service.dart';
import 'package:pili_plus/services/live_alert_lifecycle_observer.dart';
import 'package:pili_plus/services/logger.dart';
import 'package:pili_plus/services/service_locator.dart';
import 'package:pili_plus/services/whats_new_guide_service.dart';
import 'package:pili_plus/services/synapse_sync_service.dart';
import 'package:pili_plus/utils/cache_manager.dart';
import 'package:pili_plus/utils/date_utils.dart';
import 'package:pili_plus/utils/desktop/calc_window_position.dart';
import 'package:pili_plus/utils/device_utils.dart';
import 'package:pili_plus/utils/extension/core_palettes_ext.dart';
import 'package:pili_plus/utils/extension/theme_ext.dart';
import 'package:pili_plus/utils/font_utils.dart';
import 'package:pili_plus/utils/ios/pip_helper.dart';
import 'package:pili_plus/utils/json_file_handler.dart';
import 'package:pili_plus/utils/login_utils.dart';
import 'package:pili_plus/utils/max_screen_size.dart';
import 'package:pili_plus/utils/path_utils.dart';
import 'package:pili_plus/utils/platform_utils.dart';
import 'package:pili_plus/utils/request_utils.dart';
import 'package:pili_plus/utils/storage.dart';
import 'package:pili_plus/utils/storage_key.dart';
import 'package:pili_plus/utils/storage_pref.dart';
import 'package:pili_plus/utils/theme_utils.dart';
import 'package:pili_plus/utils/utils.dart';
import 'package:catcher_2/catcher_2.dart';
import 'package:collection/collection.dart';
import 'package:dynamic_color/dynamic_color.dart' show DynamicColorPlugin;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';
import 'package:window_manager/window_manager.dart';

WebViewEnvironment? webViewEnvironment;

EdgeInsets? tmpPadding;

Future<void> _initDownPath() async {
  if (PlatformUtils.isDesktop) {
    final customDownPath = Pref.downloadPath;
    if (customDownPath != null && customDownPath.isNotEmpty) {
      try {
        final dir = Directory(customDownPath);
        if (!dir.existsSync()) {
          await dir.create(recursive: true);
        }
        downloadPath = customDownPath;
      } catch (e) {
        downloadPath = defDownloadPath;
        await GStorage.setting.delete(SettingBoxKey.downloadPath);
        if (kDebugMode) {
          debugPrint('download path error: $e');
        }
      }
    } else {
      downloadPath = defDownloadPath;
    }
  } else if (Platform.isAndroid) {
    final externalStorageDirPath = (await getExternalStorageDirectory())?.path;
    downloadPath = externalStorageDirPath != null
        ? path.join(externalStorageDirPath, PathUtils.downloadDir)
        : defDownloadPath;
  } else {
    downloadPath = defDownloadPath;
  }
}

Future<void> _initTmpPath() async {
  tmpDirPath = (await getTemporaryDirectory()).path;
}

Future<void> _initAppPath() async {
  appSupportDirPath = (await getApplicationSupportDirectory()).path;
}

/// Post-first-frame startup: media/audio service (foreground service), account
/// session restore & history sync. Kept off the pre-`runApp` path so a slow
/// network or Synapse server cannot delay the first frame (black screen) or
/// trip the Android launch/foreground-service timeouts.
Future<void> _initDeferredStartup() async {
  if (PlatformUtils.isMobile ||
      Platform.isMacOS ||
      Platform.isLinux ||
      Platform.isWindows) {
    try {
      await setupServiceLocator();
    } catch (e, s) {
      CrashReporter.recordErrorSync(
        e,
        s,
        severity: CrashSeverity.handled,
        module: 'startup',
        operation: 'setupServiceLocator',
        reason: 'deferred_audio_service_init_failed',
      );
    }
  }
  try {
    await LoginUtils.initializeSession();
  } catch (e, s) {
    CrashReporter.recordErrorSync(
      e,
      s,
      severity: CrashSeverity.handled,
      module: 'startup',
      operation: 'LoginUtils.initializeSession',
      reason: 'deferred_session_init_failed',
    );
  }
  try {
    await RequestUtils.syncHistoryStatus();
  } catch (e, s) {
    CrashReporter.recordErrorSync(
      e,
      s,
      severity: CrashSeverity.handled,
      module: 'startup',
      operation: 'RequestUtils.syncHistoryStatus',
      reason: 'deferred_history_status_sync_failed',
    );
  }
}

void main() {
  var startupCompleted = false;
  runZonedGuarded(
    () async {
      CrashReporter.install();
      await _main();
      startupCompleted = true;
    },
    (error, stackTrace) {
      if (CrashReporter.shouldIgnore(error, stackTrace)) return;
      final severity = startupCompleted
          ? CrashSeverity.unhandled
          : CrashSeverity.fatal;
      CrashReporter.recordErrorSync(
        error,
        stackTrace,
        source: CrashSource.platformDispatcher,
        severity: severity,
        operation: 'mainZone',
        reason: 'uncaught_zone_error',
      );
      if (!startupCompleted) {
        Error.throwWithStackTrace(error, stackTrace);
      }
    },
  );
}

Future<void> _main() async {
  ScaledWidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await _initAppPath();
  CrashBreadcrumbs.record('main.start');
  final startupCrashReport = await CrashReporter.ensureInitialized();
  try {
    await GStorage.init();
    CrashBreadcrumbs.record('GStorage initialized');
  } catch (e, stackTrace) {
    CrashReporter.recordErrorSync(
      e,
      stackTrace,
      severity: CrashSeverity.fatal,
      operation: 'GStorage.init',
      reason: 'startup_storage_initialization_failed',
    );
    await Utils.copyText(e.toString(), needToast: false);
    if (kDebugMode) debugPrint('GStorage init error: $e');
    DeviceUtils.exitApp();
  }
  ScaledWidgetsFlutterBinding.instance.scaleFactor = Pref.uiScale;
  await Future.wait([
    _initDownPath(),
    _initTmpPath(),
    CacheManager.ensureInitialized(),
    ?FontUtils.init(),
  ]);
  Get
    ..lazyPut(AccountService.new)
    ..lazyPut(DownloadService.new);
  await registerFeatureServices();
  HttpOverrides.global = _CustomHttpOverrides();

  if (PlatformUtils.isMobile) {
    if (Platform.isAndroid) {
      MaxScreenSize.init();
      SealDownloadUtils.ensureListening();
    }
    await Future.wait([
      if (Pref.horizontalScreen) ?fullMode() else ?portraitUpMode(),
      if (Platform.isIOS) IOSPipHelper.init(),
    ]);
  } else if (Platform.isWindows) {
    if (await WebViewEnvironment.getAvailableVersion() != null) {
      webViewEnvironment = await WebViewEnvironment.create(
        settings: WebViewEnvironmentSettings(
          userDataFolder: path.join(appSupportDirPath, 'flutter_inappwebview'),
        ),
      );
    }
  }

  Request();
  // The account manager must be installed before any request; it is local &
  // cheap, unlike the rest of the session restore below.
  Request.installAccountManager();

  // Defer everything that needs the network or a foreground service until the
  // first frame has rendered. Restoring the session performs Synapse discovery
  // & coin sync against the network (10s+ HTTP timeouts with retry) and starting
  // the audio service spins up a foreground service; doing either before
  // runApp() leaves a black screen on slow/loaded devices until the system
  // declares the app unresponsive (ANR / launch timeout).
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(_initDeferredStartup());
    if (PlatformUtils.isDesktop) {
      FocusManager.instance.addEarlyKeyEventHandler(_onKeyEvent);
    }
  });
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(
      LiveAlertLifecycleObserver.instance.init().catchError((
        Object error,
        StackTrace stackTrace,
      ) {
        CrashReporter.recordErrorSync(
          error,
          stackTrace,
          severity: CrashSeverity.handled,
          module: 'live_alert',
          operation: 'LiveAlertLifecycleObserver.init',
          reason: 'live_alert_startup_failed',
        );
      }),
    );
  });

  SmartDialog.config.toast = SmartConfigToast(displayType: .onlyRefresh);

  FocusManager.instance.addEarlyKeyEventHandler(_onKeyEvent);

  if (PlatformUtils.isMobile) {
    SystemChrome.setEnabledSystemUIMode(.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        statusBarColor: Colors.transparent,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarContrastEnforced: false,
      ),
    );
    if (Platform.isAndroid) {
      FlutterDisplayMode.supported.then((mode) {
        final String? storageDisplay = GStorage.setting.get(
          SettingBoxKey.displayMode,
        );
        DisplayMode? displayMode;
        if (storageDisplay != null) {
          displayMode = mode.firstWhereOrNull(
            (e) => e.toString() == storageDisplay,
          );
        }
        FlutterDisplayMode.setPreferredMode(displayMode ?? DisplayMode.auto);
      });
    } else {
      ScreenBrightnessPlatform.instance.setAutoReset(false);
    }
  }

  if (Pref.dynamicColor) {
    await MyApp.initPlatformState();
  }

  if (Pref.enableLog) {
    // 异常捕获 logo记录
    final customParameters = {
      'Build Time': DateFormatUtils.format(
        BuildConfig.buildTime,
        format: DateFormatUtils.longFormatDs,
      ),
      'Commit Hash': BuildConfig.commitHash,
      'MPV Api Version':
          '${NativePlayer.apiVersion >> 16}.${NativePlayer.apiVersion & 0xFFFF}',
    };
    final fileHandler = await JsonFileHandler.init();

    Catcher2(
      [?fileHandler, CrashReportHandler(), const ConsoleHandler()],
      MyApp(startupCrashReport: startupCrashReport),
      logger: logger,
      customParameters: customParameters,
    );
    CrashReporter.install(force: true);
  } else {
    runApp(MyApp(startupCrashReport: startupCrashReport));
  }

  if (PlatformUtils.isDesktop) {
    final window = WindowManager.instance.getCurrent();
    if (window != null) {
      final showTitleBar = Pref.showWindowTitleBar;
      // macOS 隐藏标题栏时改用 contentUnderTitleBar，保持窗口可拖动
      final useContentUnderTitleBar = Platform.isMacOS && !showTitleBar;
      window
        ..titleBarStyle = useContentUnderTitleBar || showTitleBar
            ? .normal
            : .hidden
        ..isWindowControlButtonsVisible = true
        ..bounds = calcWindowBounds()
        ..minimumSize = DeviceUtils.desktopMinSize
        ..isVisibleInTaskbar = true
        ..title = Constants.appName;
      if (useContentUnderTitleBar) window.setContentUnderTitleBar(true);
      if (Pref.isWindowMaximized) window.maximize();
      void show([_]) => window
        ..focus()
        ..show();
      switch (WidgetsBinding.instance.schedulerPhase) {
        case .idle || .postFrameCallbacks:
          WidgetsBinding.instance.scheduleFrameCallback(show);
        case .transientCallbacks || .midFrameMicrotasks || .persistentCallbacks:
          WidgetsBinding.instance.addPostFrameCallback(show);
      }
    }
  }
}

KeyEventResult _onKeyEvent(KeyEvent event) {
  if (event is KeyDownEvent && event.logicalKey == .escape) {
    _onBack();
    return .handled;
  }
  return .ignored;
}

void _onBack() {
  if (SmartDialog.checkExist()) {
    SmartDialog.dismiss();
    return;
  }

  final route = Get.routing.route;
  if (route is GetPageRoute) {
    if (route.popDisposition == .doNotPop) {
      route.onPopInvokedWithResult(false, null);
      return;
    }
  }

  final navigator = Get.key.currentState!;
  if (navigator.canPop()) {
    navigator.pop();
  }
}

class MyApp extends StatelessWidget {
  final CrashReport? startupCrashReport;

  const MyApp({this.startupCrashReport, super.key});

  static ColorScheme? _light, _dark;

  static (ThemeData, ThemeData) getAllTheme() {
    final dynamicColor = _light != null && _dark != null && Pref.dynamicColor;

    final ColorScheme lightScheme, darkScheme;
    if (dynamicColor) {
      lightScheme = _light!;
      darkScheme = _dark!;
    } else {
      final customColor = Pref.customColor;
      final brandColor =
          colorThemeTypes.elementAtOrNull(customColor)?.color ??
          Color(customColor);
      final variant = Pref.schemeVariant;

      lightScheme = brandColor.asColorSchemeSeed(variant, .light);
      darkScheme = brandColor.asColorSchemeSeed(variant, .dark);
    }

    return (
      ThemeUtils.lightTheme = ThemeUtils.getThemeData(
        colorScheme: lightScheme,
        isDynamic: dynamicColor,
      ),
      ThemeUtils.darkTheme = ThemeUtils.getThemeData(
        isDark: true,
        colorScheme: darkScheme,
        isDynamic: dynamicColor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (light, dark) = getAllTheme();
    return GetMaterialApp(
      title: Constants.appName,
      theme: light,
      darkTheme: dark,
      themeMode: ThemeUtils.themeMode = Pref.themeMode,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      locale: const Locale("zh", "CN"),
      fallbackLocale: const Locale("zh", "CN"),
      supportedLocales: const [Locale("zh", "CN"), Locale("en", "US")],
      initialRoute: '/',
      getPages: Routes.getPages,
      defaultTransition: Pref.pageTransition,
      builder: FlutterSmartDialog.init(
        toastBuilder: CustomToast.new,
        loadingBuilder: LoadingWidget.new,
        notifyStyle: const FlutterSmartNotifyStyle(
          warningBuilder: NotifyWarning.new,
        ),
        builder: (context, child) =>
            _builder(context, child, startupCrashReport),
      ),
      navigatorObservers: [
        routeObserver,
        CrashBreadcrumbNavigatorObserver(),
        FlutterSmartDialog.observer,
      ],
      scrollBehavior: PlatformUtils.isDesktop
          ? const CustomScrollBehavior()
          : null,
    );
  }

  static Widget _builder(
    BuildContext context,
    Widget? child,
    CrashReport? startupCrashReport,
  ) {
    final uiScale = Pref.uiScale;
    final mediaQuery = MediaQuery.of(context);
    final textScaler = TextScaler.linear(Pref.defaultTextScale);
    if (uiScale != 1.0) {
      child = MediaQuery(
        data: mediaQuery.copyWith(
          textScaler: textScaler,
          size: mediaQuery.size / uiScale,
          padding: tmpPadding ?? mediaQuery.padding / uiScale,
          viewInsets: mediaQuery.viewInsets / uiScale,
          viewPadding: tmpPadding ?? mediaQuery.viewPadding / uiScale,
          devicePixelRatio: mediaQuery.devicePixelRatio * uiScale,
        ),
        child: child!,
      );
    } else {
      child = MediaQuery(
        data: mediaQuery.copyWith(
          textScaler: textScaler,
          padding: tmpPadding,
          viewPadding: tmpPadding,
        ),
        child: child!,
      );
    }
    child = InAppMiniPlayerLayer(child: child);
    child = FirstLaunchOssNoticeGate(child: child);
    child = FirstLaunchImprovementsGuideGate(child: child);
    child = WhatsNewGuideGate(child: child);
    child = SynapseSyncGate(child: child);
    if (Platform.isAndroid) {
      child = AndroidFirstLaunchPermissionGate(child: child);
    }
    if (PlatformUtils.isDesktop) {
      child = BackDetector(onBack: _onBack, child: child);
    }
    if (Platform.isAndroid) {
      child = AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          systemStatusBarContrastEnforced: false,
          statusBarIconBrightness: Theme.of(context).brightness,
        ),
        child: child,
      );
    }
    return CrashReportStartupGate(
      initialReport: startupCrashReport,
      child: child,
    );
  }

  /// from [DynamicColorBuilderState.initPlatformState]
  static Future<bool> initPlatformState() async {
    if (_light != null || _dark != null) return true;
    // Platform messages may fail, so we use a try/catch PlatformException.
    try {
      final colors = await DynamicColorPlugin.channel.invokeMethod(
        DynamicColorPlugin.methodName,
      );

      if (colors != null) {
        final corePalettes = CorePalettesExt.fromList(colors.toList());
        if (kDebugMode) {
          debugPrint('dynamic_color: Core palette detected.');
        }
        _light = corePalettes.toColorScheme();
        _dark = corePalettes.toColorScheme(brightness: Brightness.dark);
        return true;
      }
    } on PlatformException {
      if (kDebugMode) {
        debugPrint('dynamic_color: Failed to obtain core palette.');
      }
    }

    try {
      final Color? accentColor = await DynamicColorPlugin.getAccentColor();

      if (accentColor != null) {
        if (kDebugMode) {
          debugPrint('dynamic_color: Accent color detected.');
        }
        final variant = Pref.schemeVariant;
        _light = accentColor.asColorSchemeSeed(variant, .light);
        _dark = accentColor.asColorSchemeSeed(variant, .dark);
        return true;
      }
    } on PlatformException {
      if (kDebugMode) {
        debugPrint('dynamic_color: Failed to obtain accent color.');
      }
    }
    if (kDebugMode) {
      debugPrint('dynamic_color: Dynamic color not detected on this device.');
    }
    GStorage.setting.put(SettingBoxKey.dynamicColor, false);
    return false;
  }
}

class _CustomHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    // ..maxConnectionsPerHost = 32
    /// The default value is 15 seconds.
    //   ..idleTimeout = const Duration(seconds: 15);
    if (kDebugMode || Pref.badCertificateCallback) {
      client.badCertificateCallback = (cert, host, port) => true;
    }
    return client;
  }
}
