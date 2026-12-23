#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/encodable_value.h>
#include <winrt/Windows.UI.ViewManagement.h>

#include <memory>
#include <vector>

#include "file_drop.h"
#include "taskbar_buttons.h"
#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  // With |hidden| the window stays out of sight: the app opens in the tray.
  explicit FlutterWindow(const flutter::DartProject& project,
                         bool hidden = false);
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
  // Playback in the preview of the taskbar.
  std::unique_ptr<TaskbarButtons> taskbar_buttons_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> taskbar_channel_;
  void UpdateTaskbar(const flutter::EncodableValue* arguments);
  // Files that come from outside: dropped here or opened with the app.
  bool hidden_ = false;
  bool ole_ready_ = false;
  FileDrop* file_drop_ = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> files_channel_;
  void SendFiles(const char* event, const std::vector<std::wstring>& paths,
                 POINT point);
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
