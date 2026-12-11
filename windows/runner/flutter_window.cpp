#include "flutter_window.h"

#include <optional>
#include <mmdeviceapi.h>
#include <functiondiscoverykeys_devpkey.h>
#include <wrl/client.h>
#include <flutter/standard_method_codec.h>
#include <winrt/Windows.UI.h>
#include <winrt/Windows.Foundation.h>

#include "flutter/generated_plugin_registrant.h"

namespace {
// Identifiers of the global shortcuts, away from those plugins may use.
constexpr int kHotkeyBase = 0x4D00;
constexpr int kHotkeyCount = 16;
}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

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
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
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
