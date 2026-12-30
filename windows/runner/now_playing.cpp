#include "now_playing.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

// The interop interface that binds System Media Transport Controls to a Win32
// window ships with the Windows 10 SDK. It has to be included after
// <windows.h> (which now_playing.h includes) and before the C++/WinRT
// projection headers, so classic COM support is active for it.
#include <systemmediatransportcontrolsinterop.h>

#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.h>
#include <winrt/Windows.Storage.h>
#include <winrt/Windows.Storage.Streams.h>

#include <atomic>
#include <chrono>
#include <cstdint>
#include <exception>
#include <memory>
#include <mutex>
#include <optional>
#include <queue>
#include <string>

namespace {

using winrt::Windows::Media::MediaPlaybackStatus;
using winrt::Windows::Media::PlaybackPositionChangeRequestedEventArgs;
using winrt::Windows::Media::SystemMediaTransportControls;
using winrt::Windows::Media::SystemMediaTransportControlsButton;
using winrt::Windows::Media::SystemMediaTransportControlsButtonPressedEventArgs;
using winrt::Windows::Media::SystemMediaTransportControlsTimelineProperties;
using winrt::Windows::Storage::StorageFile;
using winrt::Windows::Storage::Streams::RandomAccessStreamReference;

winrt::hstring ToHString(const std::string& value) {
  // to_hstring decodes UTF-8; copying byte per character mangled any title or
  // artist outside ASCII.
  return winrt::to_hstring(value);
}

std::optional<std::string> GetUtf8(const flutter::EncodableMap& map,
                                  const std::string& key) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return std::nullopt;
  const auto* s = std::get_if<std::string>(&it->second);
  if (!s) return std::nullopt;
  return *s;
}

std::optional<int> GetInt(const flutter::EncodableMap& map,
                          const std::string& key) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return std::nullopt;
  if (const auto* i = std::get_if<int32_t>(&it->second)) return *i;
  if (const auto* i = std::get_if<int64_t>(&it->second)) {
    return static_cast<int>(*i);
  }
  if (const auto* d = std::get_if<double>(&it->second)) {
    return static_cast<int>(*d);
  }
  return std::nullopt;
}

std::optional<bool> GetBool(const flutter::EncodableMap& map,
                            const std::string& key) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return std::nullopt;
  const auto* b = std::get_if<bool>(&it->second);
  if (!b) return std::nullopt;
  return *b;
}

/// Copies a track cover into the media flyout.
///
/// This is the documented C++/WinRT SMTC pattern: open the file with
/// `StorageFile::GetFileFromPathAsync`, wrap it with
/// `RandomAccessStreamReference::CreateFromFile`, then assign it to the
/// display updater's `Thumbnail` and commit it with `Update()`. C++/WinRT
/// resumes the coroutine after the first
/// suspension on a thread-pool thread, so neither the file open nor the image
/// decode runs on the Flutter platform thread; the class is declared agile
/// with MTA threading, so the `Thumbnail` assignment is valid on that thread.
/// `alive` and `generation` are shared because the coroutine can outlive the
/// window or be overtaken by a newer track: the cover is then dropped instead
/// of touching a destroyed controller or re-showing the previous track's art.
winrt::fire_and_forget LoadThumbnail(
    std::shared_ptr<std::atomic<bool>> alive,
    std::shared_ptr<std::atomic<uint64_t>> generation,
    uint64_t expected,
    SystemMediaTransportControls controls,
    std::string path) {
  try {
    auto file = co_await
        StorageFile::GetFileFromPathAsync(winrt::to_hstring(path));
    if (!alive->load() || generation->load() != expected) {
      co_return;
    }
    // The cover is a property of the display updater, not of the controls
    // themselves; Update() is what pushes it to the flyout.
    auto updater = controls.DisplayUpdater();
    updater.Thumbnail(RandomAccessStreamReference::CreateFromFile(file));
    updater.Update();
  } catch (const std::exception&) {
    // The snapshot names this track's cover but the file cannot be read: clear
    // the flyout rather than leaving the previous track's art, and never let
    // the detached coroutine take playback down. A newer update owns the
    // flyout by now, so it is only cleared while this path is still current.
    try {
      if (alive->load() && generation->load() == expected) {
        auto updater = controls.DisplayUpdater();
        updater.Thumbnail(nullptr);
        updater.Update();
      }
    } catch (const std::exception&) {
      // Nothing left to do: the flyout just shows no cover.
    }
  }
}

}  // namespace

struct PendingCommand {
  std::string action;
  double argument;
};

struct NowPlayingController::Impl {
  HWND window = nullptr;
  SystemMediaTransportControls controls{nullptr};
  winrt::event_token button_token{};
  winrt::event_token seek_token{};
  bool has_controls = false;
  // Declared after `controls` so it is destroyed first: a transport tap that
  // arrives while the window tears down then finds no channel and is dropped.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel;

  std::mutex queue_mutex;
  std::queue<PendingCommand> pending_commands;

  // The cover currently shown, owned by the platform thread.
  std::string thumbnail_path;
  // Shared with LoadThumbnail, which resumes on a pool thread and may outlive
  // this object; see the destructor.
  std::shared_ptr<std::atomic<bool>> alive =
      std::make_shared<std::atomic<bool>>(true);
  std::shared_ptr<std::atomic<uint64_t>> thumbnail_generation =
      std::make_shared<std::atomic<uint64_t>>(0);

  ~Impl() {
    // A late thumbnail resume must not touch a half-destroyed controller.
    alive->store(false);
    if (has_controls && controls) {
      try {
        controls.ButtonPressed(button_token);
        controls.PlaybackPositionChangeRequested(seek_token);
      } catch (const winrt::hresult_error&) {
        // Window or controls may already be torn down.
      }
    }
    channel.reset();
  }

  void HandleUpdate(const flutter::EncodableMap& arguments);
  void EnqueueCommand(const std::string& action, double argument = 0.0);
  void DispatchPendingCommands();
  void UpdateThumbnail(const std::string& path);
};

NowPlayingController::NowPlayingController() : impl_(std::make_unique<Impl>()) {}

NowPlayingController::~NowPlayingController() = default;

void NowPlayingController::DispatchPendingCommands() {
  if (impl_) {
    impl_->DispatchPendingCommands();
  }
}

std::unique_ptr<NowPlayingController> NowPlayingController::Create(
    HWND window,
    flutter::BinaryMessenger* messenger) {
  std::unique_ptr<NowPlayingController> controller(new NowPlayingController());
  if (!controller->Init(window, messenger)) {
    return nullptr;
  }
  return controller;
}

bool NowPlayingController::Init(HWND window,
                                flutter::BinaryMessenger* messenger) {
  // The media flyout is an optional surface: if the runtime does not expose it
  // the app still has to start and play audio.
  try {
    auto interop = winrt::get_activation_factory<
        SystemMediaTransportControls, ISystemMediaTransportControlsInterop>();

    SystemMediaTransportControls controls{nullptr};
    const HRESULT hr = interop->GetForWindow(
        window, winrt::guid_of<SystemMediaTransportControls>(),
        winrt::put_abi(controls));
    if (FAILED(hr) || !controls) {
      return false;
    }

    impl_->window = window;
    impl_->controls = controls;
    impl_->has_controls = true;
    auto& smtc = impl_->controls;

    smtc.IsEnabled(true);
    smtc.IsPlayEnabled(true);
    smtc.IsPauseEnabled(true);
    smtc.IsNextEnabled(true);
    smtc.IsPreviousEnabled(true);

    impl_->channel = std::make_unique<
        flutter::MethodChannel<flutter::EncodableValue>>(
        messenger, "com.sayuri/now-playing",
        &flutter::StandardMethodCodec::GetInstance());

    auto* impl = impl_.get();
    impl_->button_token = smtc.ButtonPressed(
        [impl](const SystemMediaTransportControls&,
               const SystemMediaTransportControlsButtonPressedEventArgs& args) {
          std::string action;
          switch (args.Button()) {
            case SystemMediaTransportControlsButton::Play:
              action = "play";
              break;
            case SystemMediaTransportControlsButton::Pause:
              action = "pause";
              break;
            case SystemMediaTransportControlsButton::Next:
              action = "next";
              break;
            case SystemMediaTransportControlsButton::Previous:
              action = "previous";
              break;
            case SystemMediaTransportControlsButton::Stop:
              action = "pause";
              break;
            default:
              return;
          }
          impl->EnqueueCommand(action);
        });

    impl_->seek_token = smtc.PlaybackPositionChangeRequested(
        [impl](const SystemMediaTransportControls&,
               const PlaybackPositionChangeRequestedEventArgs& args) {
          // The request is a TimeSpan, which C++/WinRT projects as a
          // std::chrono::duration; the player works in milliseconds.
          const auto position =
              std::chrono::duration_cast<std::chrono::milliseconds>(
                  args.RequestedPlaybackPosition());
          impl->EnqueueCommand("seek", static_cast<double>(position.count()));
        });

    impl_->channel->SetMethodCallHandler(
        [impl](const flutter::MethodCall<flutter::EncodableValue>& call,
               std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                   result) {
          if (call.method_name() == "update") {
            const auto* arguments =
                std::get_if<flutter::EncodableMap>(call.arguments());
            if (arguments != nullptr) {
              impl->HandleUpdate(*arguments);
            }
            result->Success();
          } else {
            result->NotImplemented();
          }
        });

    return true;
  } catch (const winrt::hresult_error&) {
    return false;
  }
}

void NowPlayingController::Impl::HandleUpdate(
    const flutter::EncodableMap& arguments) {
  if (!has_controls) return;
  auto& smtc = controls;

  // The media flyout is cosmetic: a failed update must never break playback.
  try {
    const std::string title = GetUtf8(arguments, "title").value_or("");
    const std::string artist = GetUtf8(arguments, "artist").value_or("");
    const std::string album = GetUtf8(arguments, "album").value_or("");
    const int duration_ms = GetInt(arguments, "durationMs").value_or(0);
    const int position_ms = GetInt(arguments, "positionMs").value_or(0);
    const bool playing = GetBool(arguments, "playing").value_or(false);
    const std::string artwork =
        GetUtf8(arguments, "artworkPath").value_or("");

    auto updater = smtc.DisplayUpdater();
    if (title.empty()) {
      updater.ClearAll();
      updater.Update();
      smtc.PlaybackStatus(MediaPlaybackStatus::Closed);
      UpdateThumbnail(std::string());
      return;
    }

    updater.Type(winrt::Windows::Media::MediaPlaybackType::Music);
    auto music = updater.MusicProperties();
    music.Title(ToHString(title));
    music.Artist(ToHString(artist));
    music.AlbumTitle(ToHString(album));
    updater.Update();

    smtc.PlaybackStatus(playing ? MediaPlaybackStatus::Playing
                                : MediaPlaybackStatus::Paused);

    // The snapshot is pushed once a second, so only a changed cover is read
    // and decoded again.
    UpdateThumbnail(artwork);

    SystemMediaTransportControlsTimelineProperties timeline;
    timeline.StartTime(std::chrono::milliseconds(0));
    timeline.EndTime(std::chrono::milliseconds(duration_ms));
    timeline.Position(std::chrono::milliseconds(position_ms));
    timeline.MinSeekTime(std::chrono::milliseconds(0));
    timeline.MaxSeekTime(std::chrono::milliseconds(duration_ms));
    smtc.UpdateTimelineProperties(timeline);
  } catch (const winrt::hresult_error&) {
    // Keep the previous entry rather than failing the player.
  }
}

void NowPlayingController::Impl::UpdateThumbnail(const std::string& path) {
  if (path == thumbnail_path) return;
  thumbnail_path = path;
  if (path.empty()) {
    // Clearing the old cover keeps the flyout from showing the last track.
    auto updater = controls.DisplayUpdater();
    updater.Thumbnail(nullptr);
    updater.Update();
    return;
  }
  const uint64_t generation = ++*thumbnail_generation;
  LoadThumbnail(alive, thumbnail_generation, generation, controls, path);
}

void NowPlayingController::Impl::EnqueueCommand(const std::string& action,
                                                double argument) {
  if (!window || !alive->load()) return;
  {
    std::lock_guard<std::mutex> lock(queue_mutex);
    pending_commands.push(PendingCommand{action, argument});
  }
  ::PostMessage(window, NowPlayingController::kCommandMessage, 0, 0);
}

void NowPlayingController::Impl::DispatchPendingCommands() {
  if (!channel || !alive->load()) return;
  std::queue<PendingCommand> local;
  {
    std::lock_guard<std::mutex> lock(queue_mutex);
    std::swap(local, pending_commands);
  }
  while (!local.empty()) {
    const auto cmd = std::move(local.front());
    local.pop();
    flutter::EncodableMap args;
    args[flutter::EncodableValue("action")] = flutter::EncodableValue(cmd.action);
    args[flutter::EncodableValue("argument")] =
        flutter::EncodableValue(cmd.argument);
    channel->InvokeMethod("command",
                          std::make_unique<flutter::EncodableValue>(args));
  }
}
