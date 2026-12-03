#include "smtc_handler.h"

#include <flutter/standard_method_codec.h>

#include <roapi.h>
#include <windows.h>
#include <windows.foundation.h>
#include <windows.media.h>
#include <wrl/client.h>
#include <wrl/implements.h>
#include <wrl/wrappers/corewrappers.h>

#include <functional>
#include <string>

namespace {

// Only members that exist on ISystemMediaTransportControls since Windows 10
// 1507 are used; anything newer is optional for a desktop media popup.
constexpr char kChannelName[] = "pili_plus/smtc";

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

HRESULT Utf8ToHString(const std::string& utf8, HSTRING* out) {
  *out = nullptr;
  if (utf8.empty()) return S_OK;
  const int length = MultiByteToWideChar(CP_UTF8, 0, utf8.data(),
                                         static_cast<int>(utf8.size()),
                                         nullptr, 0);
  if (length <= 0) return E_INVALIDARG;
  std::wstring wide(static_cast<size_t>(length), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                      wide.data(), length);
  return WindowsCreateString(wide.c_str(), static_cast<UINT32>(wide.size()),
                             out);
}

// Receives SMTC transport button presses and forwards them to Dart.
class ButtonPressedHandler
    : public Microsoft::WRL::RuntimeClass<
          Microsoft::WRL::RuntimeClassFlags<Microsoft::WRL::ClassicCom>,
          Microsoft::WRL::FtmBase,
          ABI::Windows::Foundation::ITypedEventHandler<
              ABI::Windows::Media::ISystemMediaTransportControls*,
              ABI::Windows::Media::
                  ISystemMediaTransportControlsButtonPressedEventArgs*>> {
 public:
  using Callback = std::function<void(const char*)>;

  explicit ButtonPressedHandler(Callback callback)
      : callback_(std::move(callback)) {}

  HRESULT STDMETHODCALLTYPE Invoke(
      ABI::Windows::Media::ISystemMediaTransportControls* /*sender*/,
      ABI::Windows::Media::
          ISystemMediaTransportControlsButtonPressedEventArgs* args) override {
    if (args == nullptr) return S_OK;
    ABI::Windows::Media::SystemMediaTransportControlsButton button;
    if (FAILED(args->get_Button(&button))) return S_OK;
    switch (button) {
      case ABI::Windows::Media::SystemMediaTransportControlsButton_Play:
        callback_("play");
        break;
      case ABI::Windows::Media::SystemMediaTransportControlsButton_Pause:
      case ABI::Windows::Media::SystemMediaTransportControlsButton_Stop:
        callback_("pause");
        break;
      case ABI::Windows::Media::SystemMediaTransportControlsButton_Next:
        callback_("next");
        break;
      case ABI::Windows::Media::SystemMediaTransportControlsButton_Previous:
        callback_("previous");
        break;
      case ABI::Windows::Media::SystemMediaTransportControlsButton_FastForward:
        callback_("fastForward");
        break;
      case ABI::Windows::Media::SystemMediaTransportControlsButton_Rewind:
        callback_("rewind");
        break;
      default:
        break;
    }
    return S_OK;
  }

 private:
  Callback callback_;
};

}  // namespace

struct SmtcHandler::Impl {
  Microsoft::WRL::ComPtr<ABI::Windows::Media::ISystemMediaTransportControls>
      controls;
  Microsoft::WRL::ComPtr<ButtonPressedHandler> handler;
  EventRegistrationToken button_token{};
  bool token_valid = false;
};

SmtcHandler::SmtcHandler() : impl_(std::make_unique<Impl>()) {}

SmtcHandler::~SmtcHandler() {
  if (impl_ && impl_->token_valid && impl_->controls) {
    impl_->controls->remove_ButtonPressed(impl_->button_token);
  }
}

void SmtcHandler::Initialize(HWND hwnd, flutter::BinaryMessenger* messenger) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, kChannelName, &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });

  // The runner does not initialize the Windows Runtime; doing it here is
  // harmless if a plugin already initialized an apartment
  // (RPC_E_CHANGED_MODE is ignored), and SMTC silently stays disabled when
  // anything else fails.
  const HRESULT init = RoInitialize(RO_INIT_MULTITHREADED);
  (void)init;

  using Microsoft::WRL::Wrappers::HStringReference;
  Microsoft::WRL::ComPtr<
      ABI::Windows::Media::ISystemMediaTransportControlsInterop>
      interop;
  if (FAILED(RoGetActivationFactory(
          HStringReference(
              RuntimeClass_Windows_Media_SystemMediaTransportControls)
              .Get(),
          __uuidof(ABI::Windows::Media::
                       ISystemMediaTransportControlsInterop),
          reinterpret_cast<void**>(interop.GetAddressOf())))) {
    return;
  }

  if (FAILED(interop->GetForWindow(
          hwnd,
          __uuidof(ABI::Windows::Media::ISystemMediaTransportControls),
          reinterpret_cast<void**>(impl_->controls.GetAddressOf())))) {
    return;
  }
  if (!impl_->controls) return;

  impl_->controls->put_IsEnabled(TRUE);
  impl_->controls->put_IsPlayEnabled(TRUE);
  impl_->controls->put_IsPauseEnabled(TRUE);

  impl_->handler = Microsoft::WRL::Make<ButtonPressedHandler>(
      [this](const char* method) { InvokeDart(method); });
  if (FAILED(impl_->controls->add_ButtonPressed(
          impl_->handler.Get(), &impl_->button_token))) {
    return;
  }
  impl_->token_valid = true;
  available_ = true;
}

void SmtcHandler::UpdateMetadata(const std::string& title,
                                 const std::string& artist,
                                 const std::string& album,
                                 bool /*is_live*/) {
  if (!available_) return;
  Microsoft::WRL::ComPtr<
      ABI::Windows::Media::ISystemMediaTransportControlsDisplayUpdater>
      updater;
  if (FAILED(impl_->controls->get_DisplayUpdater(&updater)) || !updater) return;
  updater->put_Type(ABI::Windows::Media::MediaPlaybackType_Music);

  Microsoft::WRL::ComPtr<ABI::Windows::Media::IMusicDisplayProperties> music;
  if (SUCCEEDED(updater->get_MusicProperties(&music)) && music) {
    HSTRING hstr = nullptr;
    if (SUCCEEDED(Utf8ToHString(title, &hstr))) {
      music->put_Title(hstr);
      if (hstr) WindowsDeleteString(hstr);
    }
    hstr = nullptr;
    if (SUCCEEDED(Utf8ToHString(artist, &hstr))) {
      music->put_Artist(hstr);
      if (hstr) WindowsDeleteString(hstr);
    }
    hstr = nullptr;
    if (SUCCEEDED(Utf8ToHString(album, &hstr))) {
      music->put_AlbumTitle(hstr);
      if (hstr) WindowsDeleteString(hstr);
    }
  }
  updater->Update();
}

void SmtcHandler::UpdatePlayback(bool playing,
                                 bool has_previous,
                                 bool has_next,
                                 bool is_live) {
  if (!available_) return;
  impl_->controls->put_PlaybackStatus(
      playing ? ABI::Windows::Media::MediaPlaybackStatus_Playing
              : ABI::Windows::Media::MediaPlaybackStatus_Paused);
  impl_->controls->put_IsPreviousEnabled(has_previous ? TRUE : FALSE);
  impl_->controls->put_IsNextEnabled(has_next ? TRUE : FALSE);
  impl_->controls->put_IsFastForwardEnabled(is_live ? FALSE : TRUE);
  impl_->controls->put_IsRewindEnabled(is_live ? FALSE : TRUE);
}

void SmtcHandler::Clear() {
  if (!available_) return;
  impl_->controls->put_PlaybackStatus(
      ABI::Windows::Media::MediaPlaybackStatus_Closed);
  Microsoft::WRL::ComPtr<
      ABI::Windows::Media::ISystemMediaTransportControlsDisplayUpdater>
      updater;
  if (SUCCEEDED(impl_->controls->get_DisplayUpdater(&updater)) && updater) {
    updater->ClearAll();
    updater->Update();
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
