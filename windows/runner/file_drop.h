#ifndef RUNNER_FILE_DROP_H_
#define RUNNER_FILE_DROP_H_

#include <windows.h>
#include <oleidl.h>

#include <functional>
#include <string>
#include <vector>

// Files dragged from the desktop or from a folder over the window. It tells
// where the pointer is, so that the app can show what each side does.
class FileDrop : public IDropTarget {
 public:
  // |event| is dragEnter, dragMove, dragLeave or drop; the point is in pixels
  // of the client area. Only dragEnter and drop bring the paths.
  using Handler = std::function<void(const char* event,
                                     const std::vector<std::wstring>& paths,
                                     POINT point)>;

  FileDrop(HWND window, Handler handler);
  virtual ~FileDrop() = default;

  // Starts and stops receiving files. OLE must be ready in this thread.
  bool Register();
  void Revoke();

  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID id, void** object) override;
  ULONG STDMETHODCALLTYPE AddRef() override;
  ULONG STDMETHODCALLTYPE Release() override;

  HRESULT STDMETHODCALLTYPE DragEnter(IDataObject* data, DWORD keys,
                                      POINTL point, DWORD* effect) override;
  HRESULT STDMETHODCALLTYPE DragOver(DWORD keys, POINTL point,
                                     DWORD* effect) override;
  HRESULT STDMETHODCALLTYPE DragLeave() override;
  HRESULT STDMETHODCALLTYPE Drop(IDataObject* data, DWORD keys, POINTL point,
                                 DWORD* effect) override;

 private:
  static std::vector<std::wstring> Paths(IDataObject* data);
  POINT Client(POINTL point) const;

  HWND window_;
  Handler handler_;
  LONG references_ = 1;
  bool accepted_ = false;
  bool registered_ = false;
};

// Marks the WM_COPYDATA message that brings files to a running app.
constexpr ULONG_PTR kOpenFiles = 0x4D544F50;  // MTOP

#endif  // RUNNER_FILE_DROP_H_
