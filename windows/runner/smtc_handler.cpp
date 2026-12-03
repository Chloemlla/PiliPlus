#include "smtc_handler.h"

#include <flutter/standard_method_codec.h>

#include <windows.media.interop.h>

#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.h>
#include <winrt/base.h>

#include <string>
#include <vector>

namespace {

using winrt::Windows::Media::SystemMediaTransportControls;
using winrt::Windows::Media::SystemMediaTransportControlsButton;
using winrt::Windows::Media::SystemMediaTransportControlsButtonPressedEventArgs;
using winrt::Windows::Media::SystemMediaTransportControlsPlaybackStatus;

constexpr char kChannelName[] = "pili_plus/smtc";

// Flutter sends arguments as an EncodableMap with string keys.
std::string StringArg(const flutter::EncodableMap* args, const char* key) {
  if (args == nullptr) return std::string();
  for (const auto& entry : *args) {
    const auto* name = std::get_if<std::string>(&entry.first);
    if (name == nullptr || *name != key) continue;
    if (const auto* value = std::get_if<std::string>(&entry.second)) {
      return *value;
    }
    return std::string();
  }
  return std::string();
}

bool BoolArg(const flutter::EncodableMap* args, const char* key,
             bool fallback) {
  if (args == nullptr) return fallback;
  for (const auto& entry : *args) {
    const auto* name = std::get_if<std::string>(&entry.first);
    if (name == nullptr || *name != key) continue;
    if (const auto* value = std::get_if<bool>(&entry.second)) return *value;
    return fallback;
  }
  return fallback;
}

}  // namespace

struct SmtcHandler::Impl {
  SystemMediaTransportControls controls{nullptr};
  winrt::event_token button_token{};
  bool token_valid = false;
};

SmtcHandler::SmtcHandler() : impl_(std::make_unique<Impl>()) {}

SmtcHandler::~SmtcHandler() {
  if (impl_ && impl_->token_valid && impl_->controls) {
    try {
      impl_->controls.ButtonPressed(impl_->button_token);
    } catch (...) {
    }
  }
}

void SmtcHandler::Initialize(HWND hwnd, flutter::BinaryMessenger* messenger) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, kChannelName, &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });

  try {
    // The runner does not initialize COM/WinRT; do it here. An already
    // initialized apartment (e.g. STA from a plugin) raises
    // RPC_E_CHANGED_MODE, which is fine to ignore.
    try {
      winrt::init_apartment(winrt::apartment_type::multi_threaded);
    } catch (...) {
    }
    // A desktop (unpackaged) app must bind SMTC to a real window handle; any
    // failure leaves the feature disabled without blocking startup.
    auto interop = winrt::get_activation_factory<
        SystemMediaTransportControls, ISystemMediaTransportControlsInterop>();
    winrt::check_hresult(interop->GetForWindow(
        hwnd, winrt::guid_of<SystemMediaTransportControls>(),
        winrt::put_abi(impl_->controls)));
    if (!impl_->controls) return;

    impl_->controls.IsEnabled(true);
    impl_->controls.IsPlayEnabled(true);
    impl_->controls.IsPauseEnabled(true);

    impl_->button_token = impl_->controls.ButtonPressed(
        [this](const SystemMediaTransportControls&,
               const SystemMediaTransportControlsButtonPressedEventArgs& args) {
          switch (args.Button()) {
            case SystemMediaTransportControlsButton::Play:
              InvokeDart("play");
              break;
            case SystemMediaTransportControlsButton::Pause:
              InvokeDart("pause");
              break;
            case SystemMediaTransportControlsButton::Next:
              InvokeDart("next");
              break;
            case SystemMediaTransportControlsButton::Previous:
              InvokeDart("previous");
              break;
            case SystemMediaTransportControlsButton::FastForward:
              InvokeDart("fastForward");
              break;
            case SystemMediaTransportControlsButton::Rewind:
              InvokeDart("rewind");
              break;
            case SystemMediaTransportControlsButton::Stop:
              InvokeDart("pause");
              break;
            default:
              break;
          }
        });
    impl_->token_valid = true;
    available_ = true;
  } catch (...) {
    available_ = false;
  }
}

void SmtcHandler::UpdateMetadata(const std::string& title,
                                 const std::string& artist,
                                 const std::string& album,
                                 bool is_live) {
  if (!available_) return;
  try {
    auto updater = impl_->controls.DisplayUpdater();
    updater.Type(winrt::Windows::Media::MediaPlaybackType::Music);
    auto music = updater.MusicProperties();
    music.Title(winrt::to_hstring(title));
    music.Artist(winrt::to_hstring(artist));
    music.AlbumTitle(winrt::to_hstring(album));
    updater.Update();
    impl_->controls.IsPlaybackPositionEnabled(!is_live);
    impl_->controls.IsEnabled(true);
  } catch (...) {
  }
}

void SmtcHandler::UpdatePlayback(bool playing,
                                 bool has_previous,
                                 bool has_next,
                                 bool is_live) {
  if (!available_) return;
  try {
    impl_->controls.PlaybackStatus(
        playing ? SystemMediaTransportControlsPlaybackStatus::Playing
                : SystemMediaTransportControlsPlaybackStatus::Paused);
    impl_->controls.IsPreviousEnabled(has_previous);
    impl_->controls.IsNextEnabled(has_next);
    impl_->controls.IsFastForwardEnabled(!is_live);
    impl_->controls.IsRewindEnabled(!is_live);
  } catch (...) {
  }
}

void SmtcHandler::Clear() {
  if (!available_) return;
  try {
    impl_->controls.PlaybackStatus(
        SystemMediaTransportControlsPlaybackStatus::Closed);
    auto updater = impl_->controls.DisplayUpdater();
    updater.ClearAll();
    updater.Update();
  } catch (...) {
  }
}

void SmtcHandler::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto& method = call.method_name();
  const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());

  if (method == "updateMetadata") {
    UpdateMetadata(StringArg(args, "title"), StringArg(args, "artist"),
                   StringArg(args, "album"), BoolArg(args, "isLive", false));
  } else if (method == "updatePlayback") {
    UpdatePlayback(BoolArg(args, "playing", false),
                   BoolArg(args, "hasPrevious", false),
                   BoolArg(args, "hasNext", false),
                   BoolArg(args, "isLive", false));
  } else if (method == "clear") {
    Clear();
  } else {
    result->NotImplemented();
    return;
  }
  result->Success();
}

void SmtcHandler::InvokeDart(const std::string& method) {
  if (!channel_) return;
  channel_->InvokeMethod<flutter::EncodableValue>(
      method, nullptr,
      [](const flutter::EncodableValue* /*reply*/) {},
      [](const std::string& /*code*/, const std::string& /*message*/,
         const flutter::EncodableValue* /*details*/) {});
}
