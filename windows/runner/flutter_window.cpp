#include "flutter_window.h"

#include <optional>
#include <mmdeviceapi.h>
#include <functiondiscoverykeys_devpkey.h>
#include <wrl/client.h>
#include <flutter/standard_method_codec.h>
#include <winrt/Windows.UI.h>
#include <winrt/Windows.Foundation.h>
#include <ole2.h>

#include "flutter/generated_plugin_registrant.h"

namespace {
// Identifiers of the global shortcuts, away from those plugins may use.
constexpr int kHotkeyBase = 0x4D00;
constexpr int kHotkeyCount = 16;
}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project, bool hidden)
    : project_(project), hidden_(hidden) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  appearance_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "music_time/appearance",
      &flutter::StandardMethodCodec::GetInstance());
  appearance_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "getSystemAccent") result->Success(SystemAccent());
    else result->NotImplemented();
  });
  try {
    winrt::init_apartment(winrt::apartment_type::single_threaded);
    appearance_apartment_initialized_ = true;
    ui_settings_ = winrt::Windows::UI::ViewManagement::UISettings();
    const HWND window = GetHandle();
    accent_changed_ = ui_settings_.ColorValuesChanged([window](const auto&, const auto&) {
      // UISettings events may arrive on a worker thread. Marshal to the runner.
      ::PostMessage(window, WM_APP + 77, 0, 0);
    });
  } catch (...) { ui_settings_ = nullptr; }
  audio_output_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "music_time/audio_output",
      &flutter::StandardMethodCodec::GetInstance());
  audio_output_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "getDefaultOutput") result->Success(DefaultAudioOutput());
    else result->NotImplemented();
  });
  hotkey_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "music_time/global_hotkeys",
      &flutter::StandardMethodCodec::GetInstance());
  hotkey_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "set") result->Success(SetHotkeys(call.arguments()));
    else result->NotImplemented();
  });
  files_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "music_time/files",
      &flutter::StandardMethodCodec::GetInstance());
  taskbar_buttons_ = std::make_unique<TaskbarButtons>(GetHandle());
  taskbar_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "music_time/taskbar",
      &flutter::StandardMethodCodec::GetInstance());
  taskbar_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "update") {
      UpdateTaskbar(call.arguments());
      result->Success();
    } else {
      result->NotImplemented();
    }
  });
  ole_ready_ = SUCCEEDED(::OleInitialize(nullptr));
  if (ole_ready_) {
    file_drop_ = new FileDrop(
        GetHandle(), [this](const char* event,
                            const std::vector<std::wstring>& paths,
                            POINT point) { SendFiles(event, paths, point); });
    file_drop_->Register();
  }
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    if (!hidden_) this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (ui_settings_) {
    try { ui_settings_.ColorValuesChanged(accent_changed_); } catch (...) {}
    ui_settings_ = nullptr;
  }
  taskbar_channel_.reset();
  taskbar_buttons_.reset();
  if (file_drop_) {
    file_drop_->Revoke();
    file_drop_->Release();
    file_drop_ = nullptr;
  }
  files_channel_.reset();
  if (ole_ready_) ::OleUninitialize();
  ole_ready_ = false;
  ClearHotkeys();
  hotkey_channel_.reset();
  audio_output_channel_.reset();
  appearance_channel_.reset();
  if (appearance_apartment_initialized_) {
    winrt::uninit_apartment();
    appearance_apartment_initialized_ = false;
  }
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_APP + 77) {
    if (appearance_channel_) {
      appearance_channel_->InvokeMethod("accentChanged",
          std::make_unique<flutter::EncodableValue>(SystemAccent()));
    }
    return 0;
  }
  if (taskbar_buttons_) {
    if (message == TaskbarButtons::CreatedMessage()) {
      taskbar_buttons_->Created();
    } else if (message == WM_SETTINGCHANGE) {
      taskbar_buttons_->ThemeChanged();
    } else if (message == WM_COMMAND && taskbar_channel_) {
      const int button = TaskbarButtons::Pressed(wparam);
      if (button >= 0) {
        taskbar_channel_->InvokeMethod(
            "pressed", std::make_unique<flutter::EncodableValue>(button));
        return 0;
      }
    }
  }
  if (message == WM_COPYDATA) {
    // A second launch, with files: it hands them over and leaves.
    const auto* sent = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
    if (sent && sent->dwData == kOpenFiles && sent->lpData &&
        sent->cbData % sizeof(wchar_t) == 0 && sent->cbData < (1u << 22)) {
      const std::wstring text(static_cast<const wchar_t*>(sent->lpData),
                              sent->cbData / sizeof(wchar_t));
      std::vector<std::wstring> paths;
      size_t start = 0;
      while (start < text.size()) {
        const size_t end = text.find(L'\n', start);
        const size_t stop = end == std::wstring::npos ? text.size() : end;
        if (stop > start) paths.push_back(text.substr(start, stop - start));
        start = stop + 1;
      }
      if (!paths.empty()) SendFiles("open", paths, POINT{});
      return TRUE;
    }
  }
  if (message == WM_HOTKEY) {
    const int id = static_cast<int>(wparam) - kHotkeyBase;
    // Plugins may register their own shortcuts: only ours are consumed.
    if (hotkey_channel_ && id >= 0 && id < kHotkeyCount) {
      hotkey_channel_->InvokeMethod("pressed",
          std::make_unique<flutter::EncodableValue>(id));
      return 0;
    }
  }
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

void FlutterWindow::UpdateTaskbar(const flutter::EncodableValue* arguments) {
  const auto* map = arguments ? std::get_if<flutter::EncodableMap>(arguments) : nullptr;
  if (!map || !taskbar_buttons_) return;
  const auto flag = [map](const char* name) {
    const auto found = map->find(flutter::EncodableValue(name));
    const auto* value = found == map->end() ? nullptr : std::get_if<bool>(&found->second);
    return value && *value;
  };
  const auto text = [map](const char* name) -> std::wstring {
    const auto found = map->find(flutter::EncodableValue(name));
    const auto* value = found == map->end() ? nullptr : std::get_if<std::string>(&found->second);
    return value ? std::wstring(winrt::to_hstring(*value)) : std::wstring();
  };
  TaskbarButtons::State state;
  state.playing = flag("playing");
  state.can_play = flag("canPlay");
  state.can_previous = flag("canPrevious");
  state.can_next = flag("canNext");
  state.previous = text("previous");
  state.play = text("play");
  state.next = text("next");
  taskbar_buttons_->Update(state);
}

void FlutterWindow::SendFiles(const char* event,
                              const std::vector<std::wstring>& paths,
                              POINT point) {
  if (!files_channel_) return;
  flutter::EncodableList list;
  for (const auto& path : paths) {
    list.push_back(flutter::EncodableValue(winrt::to_string(path)));
  }
  files_channel_->InvokeMethod(
      event, std::make_unique<flutter::EncodableValue>(flutter::EncodableMap{
                 {flutter::EncodableValue("paths"), flutter::EncodableValue(list)},
                 {flutter::EncodableValue("x"),
                  flutter::EncodableValue(static_cast<int32_t>(point.x))},
                 {flutter::EncodableValue("y"),
                  flutter::EncodableValue(static_cast<int32_t>(point.y))},
             }));
}

void FlutterWindow::ClearHotkeys() noexcept {
  for (const int id : hotkeys_) ::UnregisterHotKey(GetHandle(), id);
  hotkeys_.clear();
}

// Takes [[action, modifiers, virtual key], ...] and returns the refused actions.
flutter::EncodableValue FlutterWindow::SetHotkeys(
    const flutter::EncodableValue* arguments) {
  ClearHotkeys();
  flutter::EncodableList refused;
  const auto* list = arguments ? std::get_if<flutter::EncodableList>(arguments) : nullptr;
  if (!list) return flutter::EncodableValue(refused);
  for (const auto& entry : *list) {
    const auto* values = std::get_if<flutter::EncodableList>(&entry);
    if (!values || values->size() != 3) continue;
    const auto* action = std::get_if<int32_t>(&(*values)[0]);
    const auto* modifiers = std::get_if<int32_t>(&(*values)[1]);
    const auto* key = std::get_if<int32_t>(&(*values)[2]);
    if (!action || !modifiers || !key || *action < 0 || *action >= kHotkeyCount) continue;
    const int id = kHotkeyBase + *action;
    if (::RegisterHotKey(GetHandle(), id, static_cast<UINT>(*modifiers),
                         static_cast<UINT>(*key))) {
      hotkeys_.push_back(id);
    } else {
      refused.push_back(flutter::EncodableValue(*action));
    }
  }
  return flutter::EncodableValue(refused);
}

flutter::EncodableValue FlutterWindow::SystemAccent() noexcept {
  try {
    if (ui_settings_) {
      const auto color = ui_settings_.GetColorValue(
          winrt::Windows::UI::ViewManagement::UIColorType::Accent);
      const int64_t argb = 0xff000000LL | (static_cast<int64_t>(color.R) << 16) |
          (static_cast<int64_t>(color.G) << 8) | color.B;
      return flutter::EncodableValue(argb);
    }
  } catch (...) {}
  return flutter::EncodableValue();
}

flutter::EncodableValue FlutterWindow::DefaultAudioOutput() noexcept {
  try {
    Microsoft::WRL::ComPtr<IMMDeviceEnumerator> enumerator;
    if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
        IID_PPV_ARGS(enumerator.GetAddressOf())))) return flutter::EncodableValue();
    Microsoft::WRL::ComPtr<IMMDevice> device;
    if (FAILED(enumerator->GetDefaultAudioEndpoint(eRender, eMultimedia, device.GetAddressOf()))) return flutter::EncodableValue();
    LPWSTR raw_id = nullptr;
    if (FAILED(device->GetId(&raw_id))) return flutter::EncodableValue();
    const std::wstring identifier(raw_id);
    CoTaskMemFree(raw_id);
    std::wstring name = L"Audio output";
    Microsoft::WRL::ComPtr<IPropertyStore> properties;
    if (SUCCEEDED(device->OpenPropertyStore(STGM_READ, properties.GetAddressOf()))) {
      PROPVARIANT value{};
      if (SUCCEEDED(properties->GetValue(PKEY_Device_FriendlyName, &value)) && value.vt == VT_LPWSTR && value.pwszVal) name = value.pwszVal;
      PropVariantClear(&value);
    }
    return flutter::EncodableValue(flutter::EncodableMap{
      {flutter::EncodableValue("id"), flutter::EncodableValue(winrt::to_string(identifier))},
      {flutter::EncodableValue("name"), flutter::EncodableValue(winrt::to_string(name))},
    });
  } catch (...) { return flutter::EncodableValue(); }
}
