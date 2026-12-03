#ifndef RUNNER_SMTC_HANDLER_H_
#define RUNNER_SMTC_HANDLER_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>

#include <windows.h>

#include <memory>
#include <string>

// Bridges Windows System Media Transport Controls (SMTC) to Dart.
//
// Windows has no audio_service backend in this project, so the Dart
// VideoPlayerServiceHandler forwards metadata/playback updates here and
// receives button presses back over the same method channel.
class SmtcHandler {
 public:
  SmtcHandler();
  ~SmtcHandler();

  // Creates the SMTC for the given window and wires the method channel.
  // Must be called once from the UI thread after the engine exists.
  void Initialize(HWND hwnd, flutter::BinaryMessenger* messenger);

  bool available() const { return available_; }

  void UpdateMetadata(const std::string& title,
                      const std::string& artist,
                      const std::string& album,
                      bool is_live);
  void UpdatePlayback(bool playing,
                      bool has_previous,
                      bool has_next,
                      bool is_live);
  void Clear();

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void InvokeDart(const std::string& method);

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  bool available_ = false;

  // Opaque storage for the C++/WinRT objects keeps WinRT headers out of the
  // header file and makes a missing SDK a link-time, not compile-time, issue
  // for other translation units.
  struct Impl;
  std::unique_ptr<Impl> impl_;
};

#endif  // RUNNER_SMTC_HANDLER_H_
