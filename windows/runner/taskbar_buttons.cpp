#include "taskbar_buttons.h"

#include <commctrl.h>
#include <strsafe.h>

#include "resource.h"

TaskbarButtons::TaskbarButtons(HWND window) : window_(window) {
  const int size = ::GetSystemMetrics(SM_CXSMICON);
  for (int i = 0; i < kIcons; ++i) {
    icons_[i] = static_cast<HICON>(::LoadImageW(
        ::GetModuleHandleW(nullptr),
        MAKEINTRESOURCEW(IDI_TASKBAR_PREVIOUS_WHITE + i), IMAGE_ICON, size,
        size, LR_DEFAULTCOLOR));
  }
  light_ = LightTaskbar();
}

TaskbarButtons::~TaskbarButtons() {
  for (HICON icon : icons_) {
    if (icon) ::DestroyIcon(icon);
  }
}

UINT TaskbarButtons::CreatedMessage() {
  static const UINT message = ::RegisterWindowMessageW(L"TaskbarButtonCreated");
  return message;
}

void TaskbarButtons::Created() {
  if (!taskbar_) {
    if (FAILED(::CoCreateInstance(CLSID_TaskbarList, nullptr,
                                  CLSCTX_INPROC_SERVER,
                                  IID_PPV_ARGS(taskbar_.GetAddressOf()))) ||
        FAILED(taskbar_->HrInit())) {
      taskbar_.Reset();
      return;
    }
  }
  Apply(true);
}

void TaskbarButtons::Update(const State& state) {
  state_ = state;
  if (added_) Apply(false);
}

void TaskbarButtons::ThemeChanged() {
  const bool light = LightTaskbar();
  if (light == light_) return;
  light_ = light;
  if (added_) Apply(false);
}

int TaskbarButtons::Pressed(WPARAM wparam) {
  if (HIWORD(wparam) != THBN_CLICKED) return -1;
  const int id = static_cast<int>(LOWORD(wparam)) - static_cast<int>(kFirstId);
  return id >= 0 && id < 3 ? id : -1;
}

void TaskbarButtons::Fill(THUMBBUTTON (&buttons)[3]) const {
  const int tone = light_ ? kIcons / 2 : 0;
  const int icons[3] = {0, state_.playing ? 2 : 1, 3};
  const bool enabled[3] = {state_.can_previous, state_.can_play,
                           state_.can_next};
  const std::wstring* names[3] = {&state_.previous, &state_.play,
                                  &state_.next};
  for (int i = 0; i < 3; ++i) {
    buttons[i] = {};
    buttons[i].dwMask = static_cast<THUMBBUTTONMASK>(THB_ICON | THB_TOOLTIP |
                                                     THB_FLAGS);
    buttons[i].iId = kFirstId + i;
    buttons[i].hIcon = icons_[tone + icons[i]];
    buttons[i].dwFlags = enabled[i] ? THBF_ENABLED : THBF_DISABLED;
    ::StringCchCopyW(buttons[i].szTip, ARRAYSIZE(buttons[i].szTip),
                     names[i]->c_str());
  }
}

void TaskbarButtons::Apply(bool add) {
  if (!taskbar_) return;
  THUMBBUTTON buttons[3];
  Fill(buttons);
  if (add && SUCCEEDED(taskbar_->ThumbBarAddButtons(window_, 3, buttons))) {
    added_ = true;
    return;
  }
  // Already there: only what they show changes.
  if (SUCCEEDED(taskbar_->ThumbBarUpdateButtons(window_, 3, buttons))) {
    added_ = true;
  }
}

bool TaskbarButtons::LightTaskbar() {
  DWORD value = 0, size = sizeof(value);
  return ::RegGetValueW(
             HKEY_CURRENT_USER,
             L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
             L"SystemUsesLightTheme", RRF_RT_REG_DWORD, nullptr, &value,
             &size) == ERROR_SUCCESS &&
         value != 0;
}
