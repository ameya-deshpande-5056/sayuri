#define _SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS

#include "now_playing.h"

#include <flutter/standard_method_codec.h>

#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.h>
#include <winrt/Windows.Storage.h>
#include <winrt/Windows.Storage.Streams.h>

#include <chrono>
#include <fstream>
#include <future>
#include <iterator>
#include <optional>
#include <vector>

namespace {

// ISystemMediaTransportControlsInterop binds a SystemMediaTransportControls
// instance to a Win32 window. It is not part of the winrt projection headers,
// so declare it here with its IID.
struct __declspec(uuid("ddb0472d-c911-4a1f-86d9-dc3d71a95f5a"))
    ISystemMediaTransportControlsInterop : public IInspectable {
  virtual HRESULT STDMETHODCALLTYPE GetForWindow(
      HWND appWindow,
      REFIID riid,
      void** controls) = 0;
};

winrt::hstring ToHString(const std::string& value) {
  return winrt::hstring(value.begin(), value.end());
}

std::optional<std::string> GetUtf8(
    const flutter::EncodableMap& map,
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
  if (const auto* i = std::get_if<int>(&it->second)) return *i;
  if (const auto* d = std::get_if<double>(&it->second)) return static_cast<int>(*d);
  if (const auto* i64 = std::get_if<int64_t>(&it->second)) return static_cast<int>(*i64);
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

}  // namespace

NowPlayingController::NowPlayingController(
    HWND window,
    flutter::BinaryMessenger* messenger)
    : window_(window) {}

NowPlayingController::~NowPlayingController() {
  if (controls_ != nullptr) {
    delete static_cast<winrt::Windows::Media::SystemMediaTransportControls*>(controls_);
    controls_ = nullptr;
  }
}

std::unique_ptr<NowPlayingController> NowPlayingController::Create(
    HWND window,
    flutter::BinaryMessenger* messenger) {
  auto controller = std::make_unique<NowPlayingController>(window, messenger);
  if (!controller->Init(window)) {
    return nullptr;
  }
  return controller;
}

bool NowPlayingController::Init(HWND window) {
  window_ = window;

  winrt::com_ptr<ISystemMediaTransportControlsInterop> interop;
  {
    void* factory = nullptr;
    winrt::hstring className(L"Windows.Media.SystemMediaTransportControls");
    HRESULT hr = RoGetActivationFactory(
        className, __uuidof(ISystemMediaTransportControlsInterop), &factory);
    if (FAILED(hr) || factory == nullptr) {
      return false;
    }
    interop.attach(static_cast<ISystemMediaTransportControlsInterop*>(factory));
  }

  void* raw = nullptr;
  HRESULT hr = interop->GetForWindow(
      window,
      winrt::guid_of<winrt::Windows::Media::SystemMediaTransportControls>(),
      &raw);
  if (FAILED(hr) || raw == nullptr) {
    return false;
  }

  auto* owned = new winrt::Windows::Media::SystemMediaTransportControls(
      winrt::Windows::Media::SystemMediaTransportControls(
          raw, winrt::take_ownership_from_abi));
  controls_ = owned;
  auto& smtc = *owned;

  smtc.IsEnabled(true);
  smtc.IsPlayEnabled(true);
  smtc.IsPauseEnabled(true);
  smtc.IsNextEnabled(true);
  smtc.IsPreviousEnabled(true);
  smtc.IsSeekEnabled(true);

  smtc.ButtonPressed([this](
      const winrt::Windows::Media::SystemMediaTransportControls&,
      const winrt::Windows::Media::SystemMediaTransportControlsButtonPressedEventArgs& args) {
    using Button = winrt::Windows::Media::SystemMediaTransportControlsButton;
    std::string action;
    switch (args.Button()) {
      case Button::Play:
        action = "play";
        break;
      case Button::Pause:
        action = "pause";
        break;
      case Button::Next:
        action = "next";
        break;
      case Button::Previous:
        action = "previous";
        break;
      case Button::Stop:
        action = "pause";
        break;
      default:
        return;
    }
    SendCommand(action);
  });

  smtc.PlaybackPositionChangeRequested(
      [this](
          const winrt::Windows::Media::SystemMediaTransportControls&,
          const winrt::Windows::Media::PlaybackPositionChangeRequestedEventArgs& args) {
        // TimeSpan counts in 100-nanosecond ticks; convert to milliseconds.
        long long ms = args.RequestedPlaybackPosition().count() / 10000LL;
        SendCommand("seek", static_cast<double>(ms));
      });

  channel_ = std::make_unique<
      flutter::MethodChannel<flutter::EncodableValue>>(
      messenger,
      "com.sayuri/now-playing",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        if (call.method_name() == "update") {
          const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
          if (args != nullptr) {
            HandleUpdate(*args);
          }
          result->Success();
        } else {
          result->NotImplemented();
        }
      });

  return true;
}

void NowPlayingController::HandleUpdate(const flutter::EncodableMap& arguments) {
  if (controls_ == nullptr) return;
  auto& smtc = *static_cast<winrt::Windows::Media::SystemMediaTransportControls*>(controls_);

  std::string title = GetUtf8(arguments, "title").value_or("");
  std::string artist = GetUtf8(arguments, "artist").value_or("");
  std::string album = GetUtf8(arguments, "album").value_or("");
  int durationMs = GetInt(arguments, "durationMs").value_or(0);
  int positionMs = GetInt(arguments, "positionMs").value_or(0);
  bool playing = GetBool(arguments, "playing").value_or(false);
  std::string artworkPath = GetUtf8(arguments, "artworkPath").value_or("");

  if (title.empty()) {
    smtc.DisplayUpdater().ClearAll();
    smtc.DisplayUpdater().Update();
    smtc.PlaybackStatus(winrt::Windows::Media::MediaPlaybackStatus::Closed);
    return;
  }

  auto updater = smtc.DisplayUpdater();
  updater.Type(winrt::Windows::Media::MediaPlaybackType::Music);
  auto music = updater.MusicProperties();
  music.Title(ToHString(title));
  music.Artist(ToHString(artist));
  music.AlbumTitle(ToHString(album));

  if (!artworkPath.empty()) {
    // File I/O runs on a background thread; the SMTC property writes below
    // stay on this (platform) thread so the agile COM object is never touched
    // off-thread and there is no detached-thread race.
    std::future<std::vector<uint8_t>> bytesFuture =
        std::async(std::launch::async, [artworkPath]() {
          std::vector<uint8_t> bytes;
          std::ifstream in(artworkPath, std::ios::binary);
          if (in) {
            bytes.assign(
                (std::istreambuf_iterator<char>(in)),
                std::istreambuf_iterator<char>());
          }
          return bytes;
        });
    try {
      auto bytes = bytesFuture.get();
      if (!bytes.empty()) {
        winrt::Windows::Storage::Streams::InMemoryRandomAccessStream stream;
        winrt::Windows::Storage::Streams::DataWriter writer(stream);
        writer.WriteBytes(winrt::array_view<const uint8_t>(bytes));
        writer.StoreAsync().get();
        writer.DetachStream();
        stream.Seek(0);
        auto reference =
            winrt::Windows::Storage::Streams::RandomAccessStreamReference::CreateFromStream(stream);
        updater.Thumbnail(reference);
      }
    } catch (...) {
      // Artwork is cosmetic: a failed copy must never break playback.
    }
  }

  updater.Update();

  smtc.PlaybackStatus(
      playing ? winrt::Windows::Media::MediaPlaybackStatus::Playing
              : winrt::Windows::Media::MediaPlaybackStatus::Paused);

  winrt::Windows::Media::SystemMediaTransportControlsTimelineProperties timeline;
  timeline.StartTime(winrt::Windows::Foundation::TimeSpan(0));
  timeline.EndTime(
      winrt::Windows::Foundation::TimeSpan(std::chrono::milliseconds(durationMs)));
  timeline.Position(
      winrt::Windows::Foundation::TimeSpan(std::chrono::milliseconds(positionMs)));
  timeline.MinSeekTime(winrt::Windows::Foundation::TimeSpan(0));
  timeline.MaxSeekTime(
      winrt::Windows::Foundation::TimeSpan(std::chrono::milliseconds(durationMs)));
  smtc.UpdateTimelineProperties(timeline);
}

void NowPlayingController::SendCommand(const std::string& action, double argument) {
  if (channel_ == nullptr) return;
  flutter::EncodableMap args;
  args[flutter::EncodableValue("action")] = flutter::EncodableValue(action);
  args[flutter::EncodableValue("argument")] = flutter::EncodableValue(argument);
  channel_->InvokeMethod(
      "command",
      std::make_unique<flutter::EncodableValue>(args));
}
