#ifndef RUNNER_TASKBAR_BUTTONS_H_
#define RUNNER_TASKBAR_BUTTONS_H_

#include <windows.h>
#include <shobjidl.h>
#include <wrl/client.h>

#include <string>

// Previous, play or pause, and next in the preview that Windows shows when
// the pointer rests on the taskbar button of the app.
class TaskbarButtons {
 public:
  struct State {
    bool playing = false, can_play = false;
    bool can_previous = false, can_next = false;
    std::wstring previous, play, next;
  };

  explicit TaskbarButtons(HWND window);
  ~TaskbarButtons();

  // The message Windows sends when the button of the app exists, and again
  // every time it is made anew. Before it there is nothing to add to.
  static UINT CreatedMessage();
  void Created();

  void Update(const State& state);

  // The icons follow the taskbar: white over dark, black over light.
  void ThemeChanged();

  // Which button was pressed: 0 previous, 1 play or pause, 2 next; -1 when
  // the message is about something else.
  static int Pressed(WPARAM wparam);

 private:
  static constexpr UINT kFirstId = 0x4D40;
  static constexpr int kIcons = 8;
  void Fill(THUMBBUTTON (&buttons)[3]) const;
  void Apply(bool add);
  static bool LightTaskbar();

  HWND window_;
  Microsoft::WRL::ComPtr<ITaskbarList3> taskbar_;
  HICON icons_[kIcons] = {};
  State state_;
  bool light_ = false;
  bool added_ = false;
};

#endif  // RUNNER_TASKBAR_BUTTONS_H_
