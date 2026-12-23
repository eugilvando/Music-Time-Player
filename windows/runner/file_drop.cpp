#include "file_drop.h"

#include <ole2.h>
#include <shellapi.h>

#include <utility>

FileDrop::FileDrop(HWND window, Handler handler)
    : window_(window), handler_(std::move(handler)) {}

bool FileDrop::Register() {
  registered_ = SUCCEEDED(::RegisterDragDrop(window_, this));
  return registered_;
}

void FileDrop::Revoke() {
  if (registered_) ::RevokeDragDrop(window_);
  registered_ = false;
}

HRESULT FileDrop::QueryInterface(REFIID id, void** object) {
  if (!object) return E_POINTER;
  if (id == IID_IUnknown || id == IID_IDropTarget) {
    *object = static_cast<IDropTarget*>(this);
    AddRef();
    return S_OK;
  }
  *object = nullptr;
  return E_NOINTERFACE;
}

ULONG FileDrop::AddRef() { return ::InterlockedIncrement(&references_); }

ULONG FileDrop::Release() {
  const LONG left = ::InterlockedDecrement(&references_);
  if (left == 0) delete this;
  return left;
}

std::vector<std::wstring> FileDrop::Paths(IDataObject* data) {
  std::vector<std::wstring> paths;
  if (!data) return paths;
  FORMATETC format{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
  STGMEDIUM medium{};
  if (FAILED(data->GetData(&format, &medium))) return paths;
  const HDROP drop = static_cast<HDROP>(::GlobalLock(medium.hGlobal));
  if (drop) {
    const UINT count = ::DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
    for (UINT i = 0; i < count; ++i) {
      const UINT length = ::DragQueryFileW(drop, i, nullptr, 0);
      std::wstring path(static_cast<size_t>(length) + 1, L'\0');
      ::DragQueryFileW(drop, i, path.data(), length + 1);
      path.resize(length);
      if (!path.empty()) paths.push_back(std::move(path));
    }
    ::GlobalUnlock(medium.hGlobal);
  }
  ::ReleaseStgMedium(&medium);
  return paths;
}

POINT FileDrop::Client(POINTL point) const {
  POINT client{point.x, point.y};
  ::ScreenToClient(window_, &client);
  return client;
}

HRESULT FileDrop::DragEnter(IDataObject* data, DWORD, POINTL point,
                            DWORD* effect) {
  const auto paths = Paths(data);
  accepted_ = !paths.empty();
  *effect = accepted_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;
  if (accepted_) handler_("dragEnter", paths, Client(point));
  return S_OK;
}

HRESULT FileDrop::DragOver(DWORD, POINTL point, DWORD* effect) {
  *effect = accepted_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;
  if (accepted_) handler_("dragMove", {}, Client(point));
  return S_OK;
}

HRESULT FileDrop::DragLeave() {
  if (accepted_) handler_("dragLeave", {}, POINT{});
  accepted_ = false;
  return S_OK;
}

HRESULT FileDrop::Drop(IDataObject* data, DWORD, POINTL point, DWORD* effect) {
  const auto paths = Paths(data);
  // Never a move: the files stay where they are.
  *effect = paths.empty() ? DROPEFFECT_NONE : DROPEFFECT_COPY;
  handler_(paths.empty() ? "dragLeave" : "drop", paths, Client(point));
  accepted_ = false;
  return S_OK;
}
