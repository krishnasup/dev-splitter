#ifndef RUNNER_MEDIA_ENGINE_PLUGIN_H_
#define RUNNER_MEDIA_ENGINE_PLUGIN_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>

#include <functional>
#include <memory>
#include <mutex>
#include <queue>

constexpr UINT WM_APP_MEDIA_CALLBACK = WM_APP + 101;

class MediaEnginePlugin {
 public:
  MediaEnginePlugin(HWND hwnd, flutter::BinaryMessenger* messenger);
  ~MediaEnginePlugin();

  void DrainCallbacks();

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void PostToMain(std::function<void()> fn);

  HWND hwnd_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::mutex callback_mutex_;
  std::queue<std::function<void()>> callback_queue_;
};

#endif  // RUNNER_MEDIA_ENGINE_PLUGIN_H_
