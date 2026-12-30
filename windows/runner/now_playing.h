#ifndef RUNNER_NOW_PLAYING_H_
#define RUNNER_NOW_PLAYING_H_

#include <windows.h>

#include <flutter/binary_messenger.h>

#include <memory>

/// The Windows now-playing surface.
///
/// Windows has no WidgetKit equivalent for an unpackaged desktop app, but the
/// shell's media flyout, the lock screen and the volume overlay all render the
/// System Media Transport Controls. This class owns that surface: it forwards
/// the snapshot the Flutter player pushes on `com.sayuri/now-playing`, shows
/// the track, its cover and the transport buttons, and sends taps back to the
/// one Flutter player. Nothing here decodes audio, and the cover file is read
/// off the platform thread.
///
/// The C++/WinRT types live in the implementation, so this header — which
/// every runner translation unit includes — stays a plain Win32 header and the
/// C++/WinRT include order is a single implementation detail.
class NowPlayingController {
 public:
  // Posted to the host HWND from WinRT callback threads so MethodChannel calls
  // always run on the Win32/Flutter platform thread.
  static constexpr UINT kCommandMessage = WM_APP + 0x42;

  static std::unique_ptr<NowPlayingController> Create(
      HWND window,
      flutter::BinaryMessenger* messenger);
  ~NowPlayingController();

  NowPlayingController(const NowPlayingController&) = delete;
  NowPlayingController& operator=(const NowPlayingController&) = delete;

  // Drains commands queued from WinRT callback threads. Must be called on the
  // Win32 main thread in response to kCommandMessage.
  void DispatchPendingCommands();

 private:
  struct Impl;

  NowPlayingController();
  bool Init(HWND window, flutter::BinaryMessenger* messenger);

  std::unique_ptr<Impl> impl_;
};

#endif  // RUNNER_NOW_PLAYING_H_
