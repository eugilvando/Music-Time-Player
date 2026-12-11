#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/encodable_value.h>
#include <winrt/Windows.UI.ViewManagement.h>

#include <memory>
#include <vector>

#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> appearance_channel_;
  winrt::Windows::UI::ViewManagement::UISettings ui_settings_{nullptr};
  winrt::event_token accent_changed_{};
  bool appearance_apartment_initialized_ = false;
  flutter::EncodableValue SystemAccent() noexcept;
  flutter::EncodableValue DefaultAudioOutput() noexcept;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> audio_output_channel_;
  // Global shortcuts: identifiers registered for this window.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> hotkey_channel_;
  std::vector<int> hotkeys_;
  flutter::EncodableValue SetHotkeys(const flutter::EncodableValue* arguments);
  void ClearHotkeys() noexcept;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
