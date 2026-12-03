import 'dart:io';

import 'package:pili_plus/plugin/pl_player/controller.dart';
import 'package:pili_plus/services/service_locator.dart';
import 'package:pili_plus/utils/storage_pref.dart';
import 'package:audio_session/audio_session.dart';

class AudioSessionHandler {
  late AudioSession _session;
  late final Future<void> _ready;

  /// 恢复播放的回调；由中断前的实际播放方注入，避免恢复时串到别的页面。
  void Function()? _resume;
  double? _volumeBeforeDuck;

  AudioSessionHandler() {
    _ready = initSession();
  }

  Future<bool> setActive(bool active) async {
    await _ready;
    return _session.setActive(active);
  }

  Future<void> _configureSession() async {
    if (Pref.mixWithOthers && Platform.isIOS) {
      // iOS 只能通过 AVAudioSession 类别表达“与其他应用同时播放”
      await _session.configure(
        const AudioSessionConfiguration(
          avAudioSessionCategory: AVAudioSessionCategory.playback,
          avAudioSessionCategoryOptions:
              AVAudioSessionCategoryOptions.mixWithOthers,
          avAudioSessionMode: AVAudioSessionMode.defaultMode,
          avAudioSessionRouteSharingPolicy:
              AVAudioSessionRouteSharingPolicy.defaultPolicy,
          avAudioSessionSetActiveOptions: AVAudioSessionSetActiveOptions.none,
        ),
      );
    } else {
      await _session.configure(const AudioSessionConfiguration.music());
    }
  }

  /// 设置项变化后重新配置会话（不重启播放）。
  Future<void> reconfigure() async {
    await _ready;
    _resume = null;
    await _session.setActive(false);
    await _configureSession();
  }

  Future<void> initSession() async {
    try {
      _session = await AudioSession.instance;
    } catch (_) {
      // 平台没有 audio_session 实现时静默降级（不影响播放）
      return;
    }
    await _configureSession();

    _session.interruptionEventStream.listen(_onInterrupted);

    // 耳机拔出暂停
    _session.becomingNoisyEventStream.listen((_) {
      _resume = null;
      final onPause = videoPlayerServiceHandler?.onPause;
      if (onPause != null) {
        onPause();
      } else {
        PlPlayerController.pauseIfExists();
      }
    });
  }

  void _applyDuck({required bool duck}) {
    final player = PlPlayerController.instance;
    if (player == null) return;
    if (duck) {
      _volumeBeforeDuck ??= player.volume.value;
      player.setVolume(_volumeBeforeDuck! * 0.5, showIndicator: false);
    } else {
      final restore = _volumeBeforeDuck;
      _volumeBeforeDuck = null;
      if (restore != null) {
        player.setVolume(restore, showIndicator: false);
      }
    }
  }

  void _onInterrupted(AudioInterruptionEvent event) {
    final handler = videoPlayerServiceHandler;
    final player = PlPlayerController.instance;

    if (event.type == .duck) {
      _applyDuck(duck: event.begin);
      return;
    }

    if (event.begin) {
      // 允许与其他应用同时播放时，Android 的 pause 型中断（多为竞品以
      // GAIN 抢焦点）不打断本应用；iOS 的 unknown 表示中断开始，仍按暂停处理。
      if (Pref.mixWithOthers && (event.type == .pause || Platform.isAndroid)) {
        return;
      }
      final isAudioPlaying = handler?.isPlaying;
      if (isAudioPlaying != null) {
        if (!isAudioPlaying()) return;
        final onPlay = handler!.onPlay;
        _resume = () {
          // 中断期间用户可能已经切换了播放目标，身份不符就不恢复
          if (identical(videoPlayerServiceHandler?.onPlay, onPlay)) {
            onPlay?.call();
          }
        };
        handler.onPause?.call();
      } else if (player != null && player.playerStatus.isPlaying) {
        final owner = PlPlayerController.playOwner;
        _resume = () {
          if (identical(PlPlayerController.instance, player) &&
              PlPlayerController.playOwner == owner &&
              videoPlayerServiceHandler?.isPlaying == null) {
            player.play();
          }
        };
        player.pause(isInterrupt: true);
      }
    } else {
      if (event.type == .pause) {
        final resume = _resume;
        _resume = null;
        resume?.call();
      }
    }
  }
}
