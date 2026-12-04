#ifndef RUNNER_NOW_PLAYING_H_
#define RUNNER_NOW_PLAYING_H_

#include <windows.h>

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>

#include <memory>
#include <string>

/// The Windows now-playing surface.
///
/// Windows has no WidgetKit equivalent for an unpackaged desktop app, but the
/// shell's media flyout, the lock screen and the volume overlay all render the
/// System Media Transport Controls. This class owns that surface: it forwards
/// the snapshot the Flutter player pushes on `com.sayuri/now-playing`, shows
/// artwork and transport buttons, and sends taps back to the one Flutter
/// player. Nothing here decodes audio.
class NowPlayingController {
 public:
  static std::unique_ptr<NowPlayingController> Create(
      HWND window,
      flutter::BinaryMessenger* messenger);
  ~NowPlayingController();

 private:
  NowPlayingController(HWND window, flutter::BinaryMessenger* messenger);
  bool Init(HWND window);

  void HandleUpdate(const flutter::EncodableMap& arguments);
  void SendCommand(const std::string& action, double argument = 0.0);

  HWND window_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  void* controls_ = nullptr;  // Windows::Media::SystemMediaTransportControls
};

#endif  // RUNNER_NOW_PLAYING_H_
