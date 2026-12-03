import 'dart:io';

import 'package:flutter/services.dart';
import 'package:pili_plus/services/audio_handler.dart';
import 'package:pili_plus/services/service_locator.dart';

/// 把播放状态同步到 Windows 系统媒体控制（SMTC）。
///
/// Windows 没有 audio_service 后端，原生 runner 负责创建 SMTC 并把按键回传，
/// 这里只做双向转发。非 Windows 平台上是空实现。
final class WindowsSmtcService {
  WindowsSmtcService._();

  static final instance = WindowsSmtcService._();

  static const _channel = MethodChannel('pili_plus/smtc');

  bool _initialized = false;

  bool get isSupported => Platform.isWindows;

  /// 在 Windows 上于服务初始化后调用一次。
  void ensureInitialized() {
    if (!isSupported || _initialized) return;
    _initialized = true;
    _channel.setMethodCallHandler(_onCall);
  }

  Future<void> _onCall(MethodCall call) async {
    final handler = videoPlayerServiceHandler;
    if (handler == null) return;
    switch (call.method) {
      case 'play':
        await handler.play();
      case 'pause':
        await handler.pause();
      case 'next':
        if (handler.onNext case final onNext?) {
          await onNext();
        } else {
          handler.onSkipToNext?.call();
        }
      case 'previous':
        if (handler.onPrevious case final onPrevious?) {
          await onPrevious();
        } else {
          handler.onSkipToPrevious?.call();
        }
      case 'fastForward':
        await handler.seekRelative(const Duration(seconds: 10));
      case 'rewind':
        await handler.seekRelative(const Duration(seconds: -10));
    }
  }

  Future<void> _invoke(String method, [Map<String, Object?>? args]) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // 旧版 runner 没有通道实现时静默跳过
    } on PlatformException {
      // 原生侧不可用（如系统不支持 SMTC）不影响播放
    }
  }

  Future<void> updateMetadata({
    required String title,
    required String artist,
    required bool isLive,
  }) => _invoke('updateMetadata', {
    'title': title,
    'artist': artist,
    'album': '',
    'isLive': isLive,
  });

  Future<void> updatePlayback({
    required bool playing,
    required bool hasPrevious,
    required bool hasNext,
    required bool isLive,
  }) => _invoke('updatePlayback', {
    'playing': playing,
    'hasPrevious': hasPrevious,
    'hasNext': hasNext,
    'isLive': isLive,
  });

  Future<void> clear() => _invoke('clear');
}
