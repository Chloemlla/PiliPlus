#include "smtc_handler.h"

#include <flutter/standard_method_codec.h>

#include <roapi.h>
#include <systemmediatransportcontrolsinterop.h>
#include <windows.h>
#include <windows.foundation.h>
#include <windows.media.h>
#include <wrl/client.h>
#include <wrl/implements.h>
#include <wrl/wrappers/corewrappers.h>

#include <functional>
#include <string>

namespace {

constexpr char kChannelName[] = "pili_plus/smtc";

using ABI::Windows::Foundation::
    ITypedEventHandler;  // specialized by windows.media.h below
using ABI::Windows::Media::IMusicDisplayProperties;
using ABI::Windows::Media::ISystemMediaTransportControls;
using ABI::Windows::Media::
    ISystemMediaTransportControlsButtonPressedEventArgs;
using ABI::Windows::Media::
    ISystemMediaTransportControlsDisplayUpdater;
using ABI::Windows::Media::MediaPlaybackStatus;
using ABI::Windows::Media::MediaPlaybackType;
using ABI::Windows::Media::SystemMediaTransportControls;
using ABI::Windows::Media::
    SystemMediaTransportControlsButtonPressedEventArgs;
using ABI::Windows::Media::SystemMediaTransportControlsButton;

// windows.media.h registers the MIDL specialization for these exact parameter
// types; using the ISystemMediaTransportControls* form instead trips the
// "interface instance has not been specialized by MIDL" static assertion.
using ButtonPressedHandlerInterface =
    ABI::Windows::Foundation::__FITypedEventHandler_2_Windows__CMedia__CSystemMediaTransportControls_Windows__CMedia__CSystemMediaTransportControlsButtonPressedEventArgs_t;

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
          ButtonPressedHandlerInterface> {
 public:
  using Callback = std::function<void(const char*)>;

  explicit ButtonPressedHandler(Callback callback)
      : callback_(std::move(callback)) {}

  // ITypedEventHandler_impl declares Invoke with the ABI types of the
  // aggregate arguments, i.e. the default interfaces, not the runtime classes.
  HRESULT STDMETHODCALLTYPE Invoke(
      ISystemMediaTransportControls* /*sender*/,
      ISystemMediaTransportControlsButtonPressedEventArgs* event_args)
      override {
    if (event_args == nullptr) return S_OK;
    SystemMediaTransportControlsButton button;
    if (FAILED(event_args->get_Button(&button))) return S_OK;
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
  Microsoft::WRL::ComPtr<ISystemMediaTransportControls> controls;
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

  // The runner does not initialize the Windows Runtime. RPC_E_CHANGED_MODE
  // means someone already picked an apartment, which is fine.
  RoInitialize(RO_INIT_MULTITHREADED);

  using Microsoft::WRL::Wrappers::HStringReference;
  Microsoft::WRL::ComPtr<ISystemMediaTransportControlsInterop> interop;
  if (FAILED(RoGetActivationFactory(
          HStringReference(
              RuntimeClass_Windows_Media_SystemMediaTransportControls)
              .Get(),
          __uuidof(ISystemMediaTransportControlsInterop),
          reinterpret_cast<void**>(interop.GetAddressOf())))) {
    return;
  }

  if (FAILED(interop->GetForWindow(
          hwnd, __uuidof(ISystemMediaTransportControls),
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
                                 bool /*is_live*/) {
  if (!available_) return;
  Microsoft::WRL::ComPtr<ISystemMediaTransportControlsDisplayUpdater> updater;
  if (FAILED(impl_->controls->get_DisplayUpdater(&updater)) || !updater) return;
  updater->put_Type(ABI::Windows::Media::MediaPlaybackType_Music);

  Microsoft::WRL::ComPtr<IMusicDisplayProperties> music;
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
  Microsoft::WRL::ComPtr<ISystemMediaTransportControlsDisplayUpdater> updater;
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
                   BoolArg(args, "isLive", false));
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
  channel_->InvokeMethod(method, nullptr);
}
