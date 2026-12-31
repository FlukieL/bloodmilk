// Owns the output window and the control panel on one STA thread, so dragging a
// window never stalls rendering. Everything reaches Blood through bm_host_poll.
#include "internal.h"
#include <cmath>
#include <objbase.h>
#include <shellapi.h>
#include <shlobj.h>
#include <windowsx.h>
#include <dwmapi.h>
#include <wrl.h>
#include <DispatcherQueue.h>
#include <atomic>
#include <algorithm>
#include <deque>
#include <mutex>
#include <thread>
#include <vector>
#include <WebView2.h>
#include "webview.h"

using Microsoft::WRL::Callback;
using Microsoft::WRL::ComPtr;

namespace {
constexpr UINT WM_BM_TITLE = WM_APP + 12, WM_BM_FULL = WM_APP + 1, WM_BM_TOP = WM_APP + 2, WM_BM_PANEL = WM_APP + 3, WM_BM_SEND = WM_APP + 4, WM_BM_STOP = WM_APP + 5,
    WM_BM_PLACE = WM_APP + 6, WM_BM_WINDOW = WM_APP + 7, WM_BM_VIEW = WM_APP + 8, WM_BM_FRAME = WM_APP + 9,
    WM_BM_PREPARE = WM_APP + 10, WM_BM_DRAWN = WM_APP + 11;

std::mutex g_lock;
std::deque<std::string> g_events, g_sends;
std::string g_error;
std::wstring g_data, g_ui, g_title, g_caption;
std::thread g_thread;
std::atomic<bool> g_stop{false};
std::atomic<int> g_hz{60};
std::atomic<bool> g_picture{false}; // the first frame is on screen
HWND g_win, g_panel, g_hidden, g_cover; // the cover shows the launch animation over the loading page
bool g_full, g_top, g_panel_wanted;
// The controls draw their own title bar, unless the browser is too old to drag by it.
bool g_own_bar = true, g_placing, g_open_max;
bool g_opening, g_drawn; // the page is on its way, or complete
ULONGLONG g_since; // when the launch animation began
RECT g_place_want; bool g_place_max;
WINDOWPLACEMENT g_place{sizeof(WINDOWPLACEMENT)};
ComPtr<ICoreWebView2Controller> g_ctl;
ComPtr<ICoreWebView2> g_web;
ULONGLONG g_moved;
bool g_cursor_hidden;

std::vector<HMONITOR> monitors() {
    std::vector<HMONITOR> m;
    EnumDisplayMonitors(nullptr, nullptr, [](HMONITOR h, HDC, LPRECT, LPARAM p) -> BOOL { ((std::vector<HMONITOR> *)p)->push_back(h); return TRUE; }, (LPARAM)&m);
    return m;
}

// The exact rate, such as 119.88 Hz. The ordinary call only knows whole numbers.
int exact_refresh(const wchar_t *device) {
    UINT32 np = 0, nm = 0;
    if (GetDisplayConfigBufferSizes(QDC_ONLY_ACTIVE_PATHS, &np, &nm) != ERROR_SUCCESS) return 0;
    std::vector<DISPLAYCONFIG_PATH_INFO> paths(np);
    std::vector<DISPLAYCONFIG_MODE_INFO> modes(nm);
    if (QueryDisplayConfig(QDC_ONLY_ACTIVE_PATHS, &np, paths.data(), &nm, modes.data(), nullptr) != ERROR_SUCCESS) return 0;
    for (UINT32 i = 0; i < np; i++) {
        DISPLAYCONFIG_SOURCE_DEVICE_NAME n{};
        n.header = {DISPLAYCONFIG_DEVICE_INFO_GET_SOURCE_NAME, sizeof n, paths[i].sourceInfo.adapterId, paths[i].sourceInfo.id};
        const DISPLAYCONFIG_RATIONAL r = paths[i].targetInfo.refreshRate;
        if (DisplayConfigGetDeviceInfo(&n.header) == ERROR_SUCCESS && !wcscmp(n.viewGdiDeviceName, device) && r.Denominator) return (int)(1000ull * r.Numerator / r.Denominator);
    }
    return 0;
}

void read_refresh() {
    static std::wstring was;
    MONITORINFOEXW mi{};
    mi.cbSize = sizeof mi;
    DEVMODEW dm{};
    dm.dmSize = sizeof dm;
    if (GetMonitorInfoW(MonitorFromWindow(g_win, MONITOR_DEFAULTTONEAREST), &mi) && EnumDisplaySettingsW(mi.szDevice, ENUM_CURRENT_SETTINGS, &dm) && dm.dmDisplayFrequency > 1) {
        const std::wstring now = mi.szDevice + std::to_wstring(dm.dmDisplayFrequency);
        if (now == was) return;
        was = now;
        const int whole = (int)dm.dmDisplayFrequency * 1000, exact = exact_refresh(mi.szDevice);
        g_hz = std::abs(exact - whole) <= 1000 ? exact : whole;
    }
}

void set_full(bool on, int monitor) {
    if (on && !g_full) GetWindowPlacement(g_win, &g_place);
    if (on) {
        auto all = monitors();
        HMONITOR m = monitor >= 0 && (size_t)monitor < all.size() ? all[monitor] : MonitorFromWindow(g_win, MONITOR_DEFAULTTONEAREST);
        MONITORINFO mi{sizeof mi};
        GetMonitorInfoW(m, &mi);
        SetWindowLongPtrW(g_win, GWL_STYLE, WS_POPUP | WS_VISIBLE);
        SetWindowPos(g_win, HWND_TOP, mi.rcMonitor.left, mi.rcMonitor.top, mi.rcMonitor.right - mi.rcMonitor.left,
                     mi.rcMonitor.bottom - mi.rcMonitor.top, SWP_FRAMECHANGED | SWP_NOOWNERZORDER);
    } else if (g_full) {
        SetWindowLongPtrW(g_win, GWL_STYLE, WS_OVERLAPPEDWINDOW | WS_VISIBLE);
        SetWindowPlacement(g_win, &g_place);
        SetWindowPos(g_win, g_top ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_FRAMECHANGED);
    }
    g_full = on;
}

const char *key_name(WPARAM vk, char *buf) {
    switch (vk) {
        case VK_ESCAPE: return "Escape"; case VK_SPACE: return "Space"; case VK_LEFT: return "Left"; case VK_RIGHT: return "Right";
        case VK_UP: return "Up"; case VK_DOWN: return "Down"; case VK_TAB: return "Tab"; case VK_RETURN: return "Enter";
        case VK_BACK: return "Backspace"; case VK_PRIOR: return "PageUp"; case VK_NEXT: return "PageDown"; case VK_HOME: return "Home";
        case VK_END: return "End"; case VK_INSERT: return "Insert"; case VK_DELETE: return "Delete"; case VK_PAUSE: return "Pause";
    }
    // The control panel names keys the same way (keyName in panel.js).
    if (vk >= VK_NUMPAD0 && vk <= VK_NUMPAD9) { sprintf_s(buf, 8, "Num%d", (int)(vk - VK_NUMPAD0)); return buf; }
    if (vk >= VK_OEM_1 && vk <= VK_OEM_102) {
        const UINT c = MapVirtualKeyW((UINT)vk, MAPVK_VK_TO_CHAR) & 0x7fff;
        if (c > 32 && c < 127) { buf[0] = (char)c; buf[1] = 0; return buf; }
    }
    if (vk >= VK_F1 && vk <= VK_F24) { sprintf_s(buf, 8, "F%d", (int)(vk - VK_F1 + 1)); return buf; }
    if ((vk >= 'A' && vk <= 'Z') || (vk >= '0' && vk <= '9')) { buf[0] = (char)vk; buf[1] = 0; return buf; }
    return nullptr;
}

constexpr COLORREF DARK = RGB(0x14, 0x0b, 0x0e), BAR = RGB(0x20, 0x13, 0x1a); // --bg and --panel in style.css
COLORREF g_bar = BAR, g_back = DARK; // what the panel asked for since
int g_zoom = 100;

int bar_height(HWND h) { return MulDiv(57, GetDpiForWindow(h), 96); } // the page's title bar

// What the picture window shows until the first frame. Without it Windows shows white.
void paint_loading(HWND h, HDC dc) {
    RECT r; GetClientRect(h, &r);
    HBRUSH b = CreateSolidBrush(DARK);
    FillRect(dc, &r, b);
    DeleteObject(b);
    HFONT f = CreateFontW(-MulDiv(22, GetDpiForWindow(h), 96), 0, 0, 0, FW_SEMIBOLD, 0, 0, 0, DEFAULT_CHARSET, 0, 0, CLEARTYPE_QUALITY, 0, L"Segoe UI");
    HGDIOBJ old = SelectObject(dc, f);
    SetBkMode(dc, TRANSPARENT); SetTextColor(dc, RGB(0xc5, 0xae, 0xb2));
    DrawTextW(dc, g_title.c_str(), -1, &r, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
    SelectObject(dc, old);
    DeleteObject(f);
    f = CreateFontW(-MulDiv(14, GetDpiForWindow(h), 96), 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, 0, 0, CLEARTYPE_QUALITY, 0, L"Segoe UI");
    SelectObject(dc, f);
    r.top += MulDiv(64, GetDpiForWindow(h), 96);
    DrawTextW(dc, L"Right-click to open the settings", -1, &r, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
    SelectObject(dc, old);
    DeleteObject(f);
}

// The launch animation: the logo fills up while the page loads.
void paint_opening(HWND h, HDC to) {
    static HBITMAP logo; static int logo_size;
    RECT r; GetClientRect(h, &r);
    const int w = r.right, hh = r.bottom, dpi = GetDpiForWindow(h), size = MulDiv(144, dpi, 96), bar = bar_height(h);
    if (w < 1 || hh < 1) return;
    HDC dc = CreateCompatibleDC(to), pic = CreateCompatibleDC(to);
    if (!logo || logo_size != size) {
        if (logo) DeleteObject(logo);
        BITMAPINFO bi{}; bi.bmiHeader = {sizeof(BITMAPINFOHEADER), size, -size, 1, 32, BI_RGB};
        void *px = nullptr;
        logo = CreateDIBSection(to, &bi, DIB_RGB_COLORS, &px, nullptr, 0); logo_size = size;
        HGDIOBJ o = SelectObject(pic, logo);
        if (HICON icon = (HICON)LoadImageW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(1), IMAGE_ICON, size, size, 0)) { DrawIconEx(pic, 0, 0, icon, size, size, 0, nullptr, DI_NORMAL); DestroyIcon(icon); }
        SelectObject(pic, o);
    }
    HBITMAP page = CreateCompatibleBitmap(to, w, hh);
    HGDIOBJ old = SelectObject(dc, page), was = SelectObject(pic, logo);
    HBRUSH b = CreateSolidBrush(g_back); FillRect(dc, &r, b); DeleteObject(b);
    RECT top{0, 0, w, bar}; b = CreateSolidBrush(g_bar); FillRect(dc, &top, b); DeleteObject(b);
    const double t = (GetTickCount64() - g_since) / 1000.0, full = 1 - std::exp(-t / .9); // slows down, never quite full
    const int x = (w - size) / 2, y = (hh - size) / 2 + (int)std::lround(std::sin(t * 3.2) * size * .03), empty = (int)std::lround(size * (1 - full));
    const BLENDFUNCTION faint{AC_SRC_OVER, 0, 60, AC_SRC_ALPHA}, solid{AC_SRC_OVER, 0, 255, AC_SRC_ALPHA};
    if (empty > 0) GdiAlphaBlend(dc, x, y, size, empty, pic, 0, 0, size, empty, faint);
    if (empty < size) GdiAlphaBlend(dc, x, y + empty, size, size - empty, pic, 0, empty, size, size - empty, solid);
    BitBlt(to, 0, 0, w, hh, dc, 0, 0, SRCCOPY);
    SelectObject(pic, was); SelectObject(dc, old);
    DeleteObject(page); DeleteDC(pic); DeleteDC(dc);
}

LRESULT CALLBACK cover_proc(HWND h, UINT m, WPARAM w, LPARAM l) {
    if (m == WM_ERASEBKGND) return 1;
    if (m == WM_TIMER) { InvalidateRect(h, nullptr, FALSE); return 0; }
    if (m == WM_PAINT) { PAINTSTRUCT ps; HDC dc = BeginPaint(h, &ps); paint_opening(h, dc); EndPaint(h, &ps); return 0; }
    if (m == WM_NCHITTEST) return HTTRANSPARENT; // the window can be moved and closed meanwhile
    return DefWindowProcW(h, m, w, l);
}

LRESULT CALLBACK main_proc(HWND h, UINT m, WPARAM w, LPARAM l) {
    switch (m) {
        case WM_CLOSE: bm::post_event('Q', ""); return 0;
        case WM_ERASEBKGND: return 1;
        case WM_PAINT: {
            PAINTSTRUCT ps;
            HDC dc = BeginPaint(h, &ps);
            if (!g_picture) paint_loading(h, dc);
            EndPaint(h, &ps);
            return 0;
        }
        case WM_KEYDOWN: case WM_SYSKEYDOWN: {
            if (m == WM_SYSKEYDOWN && w == VK_F4) break;
            char b[8];
            const char *k = key_name(w, b);
            if (k) bm::post_event(l & (1 << 30) ? 'R' : 'K', std::string(GetKeyState(VK_CONTROL) < 0 ? "Ctrl+" : "") + (GetKeyState(VK_SHIFT) < 0 ? "Shift+" : "") + (GetKeyState(VK_MENU) < 0 ? "Alt+" : "") + k);
            return 0;
        }
        case WM_SYSCHAR: return 0;
        case WM_LBUTTONDBLCLK: bm::post_event('K', "DoubleClick"); return 0;
        case WM_RBUTTONUP: bm::post_event('K', "RightClick"); return 0;
        case WM_MOUSEMOVE: {
            static LPARAM last;
            if (l != last) { last = l; g_moved = GetTickCount64(); if (g_cursor_hidden) { g_cursor_hidden = false; SetCursor(LoadCursorW(nullptr, IDC_ARROW)); } }
            return 0;
        }
        case WM_SETCURSOR:
            if (LOWORD(l) == HTCLIENT) { SetCursor(g_cursor_hidden ? nullptr : LoadCursorW(nullptr, IDC_ARROW)); return TRUE; }
            break;
        case WM_TIMER:
            read_refresh();
            if (g_full && !g_cursor_hidden && GetTickCount64() - g_moved > 2500 && GetForegroundWindow() == h) { g_cursor_hidden = true; SetCursor(nullptr); }
            return 0;
        case WM_DROPFILES: {
            wchar_t p[2048];
            for (UINT i = 0, n = DragQueryFileW((HDROP)w, ~0u, nullptr, 0); i < n; i++)
                if (DragQueryFileW((HDROP)w, i, p, 2048)) bm::post_event('D', bm::utf8(p));
            DragFinish((HDROP)w);
            return 0;
        }
    }
    return DefWindowProcW(h, m, w, l);
}

// Height of the strip above the page that resizes the window by its top edge.
int grip() { return g_own_bar && !IsZoomed(g_panel) ? MulDiv(5, GetDpiForWindow(g_panel), 96) : 0; }

void fit_panel() {
    if (!g_ctl) return;
    RECT r; GetClientRect(g_panel, &r);
    r.top += grip();
    g_ctl->put_Bounds(r);
    if (g_cover) SetWindowPos(g_cover, HWND_TOP, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
}

void back_color() { // shows until the page has drawn, white otherwise
    ComPtr<ICoreWebView2Controller2> c2;
    if (g_ctl && SUCCEEDED(g_ctl.As(&c2))) c2->put_DefaultBackgroundColor({255, GetRValue(g_back), GetGValue(g_back), GetBValue(g_back)});
}

void tie_browser(bool on);
void open_panel_view() {
    if (g_ctl || g_opening) return;
    g_opening = true;
    bm::webview_environment([](ICoreWebView2Environment *env) {
        if (!env) { g_opening = false; bm::post_event('B', "The control panel needs the Microsoft Edge WebView2 runtime."); return; }
        env->CreateCoreWebView2Controller(g_panel, Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>([](HRESULT hr, ICoreWebView2Controller *c) -> HRESULT {
            if (FAILED(hr) || !c) { g_opening = false; bm::post_event('B', "The control panel could not start."); return S_OK; }
            g_ctl = c;
            back_color();
            c->put_ZoomFactor(g_zoom / 100.0);
            c->get_CoreWebView2(&g_web);
            tie_browser(true);
            ComPtr<ICoreWebView2Settings> s;
            g_web->get_Settings(&s);
            s->put_AreDefaultContextMenusEnabled(FALSE); s->put_IsStatusBarEnabled(FALSE); s->put_AreDevToolsEnabled(FALSE);
            s->put_IsZoomControlEnabled(FALSE);
            ComPtr<ICoreWebView2Settings3> s3; // F-keys belong to our hotkeys here
            if (SUCCEEDED(s.As(&s3))) s3->put_AreBrowserAcceleratorKeysEnabled(FALSE);
            ComPtr<ICoreWebView2Settings9> s9; // the page's title bar moves the window
            if (FAILED(s.As(&s9)) || FAILED(s9->put_IsNonClientRegionSupportEnabled(TRUE))) {
                g_own_bar = false;
                SetWindowPos(g_panel, nullptr, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
            }
            ComPtr<ICoreWebView2_3> w3;
            if (SUCCEEDED(g_web.As(&w3))) w3->SetVirtualHostNameToFolderMapping(L"panel.bloodmilk.example", g_ui.c_str(), COREWEBVIEW2_HOST_RESOURCE_ACCESS_KIND_DENY_CORS);
            // The panel can change settings and files, so it may only ever show our own page.
            EventRegistrationToken t;
            g_web->add_NavigationStarting(Callback<ICoreWebView2NavigationStartingEventHandler>([](ICoreWebView2 *, ICoreWebView2NavigationStartingEventArgs *a) -> HRESULT {
                LPWSTR u = nullptr;
                a->get_Uri(&u);
                if (!u || wcsncmp(u, L"https://panel.bloodmilk.example/", 32)) a->put_Cancel(TRUE);
                CoTaskMemFree(u);
                return S_OK;
            }).Get(), &t);
            g_web->add_NewWindowRequested(Callback<ICoreWebView2NewWindowRequestedEventHandler>([](ICoreWebView2 *, ICoreWebView2NewWindowRequestedEventArgs *a) -> HRESULT { a->put_Handled(TRUE); return S_OK; }).Get(), &t);
            g_web->add_WebMessageReceived(Callback<ICoreWebView2WebMessageReceivedEventHandler>([](ICoreWebView2 *, ICoreWebView2WebMessageReceivedEventArgs *a) -> HRESULT {
                // Files dropped on the page or chosen in it come along as objects. Only the browser knows their paths.
                ComPtr<ICoreWebView2WebMessageReceivedEventArgs2> a2; ComPtr<ICoreWebView2ObjectCollectionView> files; UINT32 n = 0;
                if (SUCCEEDED(a->QueryInterface(IID_PPV_ARGS(&a2))) && SUCCEEDED(a2->get_AdditionalObjects(&files)) && files && SUCCEEDED(files->get_Count(&n)) && n) {
                    for (UINT32 i = 0; i < n; i++) {
                        ComPtr<IUnknown> o; ComPtr<ICoreWebView2File> f; LPWSTR p = nullptr;
                        if (SUCCEEDED(files->GetValueAtIndex(i, &o)) && o && SUCCEEDED(o.As(&f)) && SUCCEEDED(f->get_Path(&p)) && p && *p) bm::post_event('D', bm::utf8(p));
                        CoTaskMemFree(p);
                    }
                    return S_OK;
                }
                LPWSTR j = nullptr;
                if (SUCCEEDED(a->TryGetWebMessageAsString(&j)) && j) bm::post_event('P', bm::utf8(j));
                CoTaskMemFree(j);
                return S_OK;
            }).Get(), &t);
            fit_panel();
            c->put_IsVisible(TRUE); // or it would not draw
            g_opening = false;
            g_web->Navigate(L"https://panel.bloodmilk.example/index.html");
            return S_OK;
        }).Get());
    });
}

void report_place() {
    if (!IsWindowVisible(g_panel) || IsIconic(g_panel)) return;
    WINDOWPLACEMENT p{sizeof p};
    GetWindowPlacement(g_panel, &p);
    RECT r = p.rcNormalPosition;
    if (!IsZoomed(g_panel)) GetWindowRect(g_panel, &r);
    bm::post_event('W', std::to_string(r.left) + " " + std::to_string(r.top) + " " + std::to_string(r.right - r.left) + " " + std::to_string(r.bottom - r.top) + (IsZoomed(g_panel) ? " 1" : " 0"));
}
// Puts the controls where they were, or on the nearest screen if that one is gone.
void place_panel(RECT want, bool max) {
    const bool known = want.right > want.left;
    MONITORINFO mi{sizeof mi};
    GetMonitorInfoW(known ? MonitorFromRect(&want, MONITOR_DEFAULTTONEAREST) : MonitorFromWindow(g_win, MONITOR_DEFAULTTOPRIMARY), &mi);
    const RECT k = mi.rcWork;
    const int kw = k.right - k.left, kh = k.bottom - k.top; // the first time: 70% of the screen
    const int w = std::min<int>(known ? want.right - want.left : std::max(kw * 7 / 10, 560), kw);
    const int h = std::min<int>(known ? want.bottom - want.top : std::max(kh * 7 / 10, 420), kh);
    int x = k.left + (k.right - k.left - w) / 2, y = k.top + (k.bottom - k.top - h) / 2;
    if (known) { x = std::clamp<int>(want.left, k.left - w + 160, k.right - 160); y = std::clamp<int>(want.top, k.top, k.bottom - 80); }
    g_placing = true;
    SetWindowPos(g_panel, nullptr, x, y, w, h, SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
    g_placing = false;
    g_open_max = max;
}
LRESULT CALLBACK panel_proc(HWND h, UINT m, WPARAM w, LPARAM l) {
    if (m == WM_CLOSE) { report_place(); g_panel_wanted = false; ShowWindow(h, SW_HIDE); if (g_ctl) g_ctl->put_IsVisible(!g_drawn); bm::post_event('P', "{\"cmd\":\"panel_closed\"}"); return 0; }
    if (m == WM_SIZE) fit_panel();
    if (m == WM_SIZE && g_cover) MoveWindow(g_cover, 0, 0, LOWORD(l), HIWORD(l), TRUE);
    if (m == WM_ERASEBKGND) {
        RECT r; GetClientRect(h, &r);
        HBRUSH b = CreateSolidBrush(g_bar);
        FillRect((HDC)w, &r, b);
        DeleteObject(b);
        return 1;
    }
    if (m == WM_MOVE && g_ctl) g_ctl->NotifyParentWindowPositionChanged();
    if (m == WM_WINDOWPOSCHANGED && !g_placing) SetTimer(h, 1, 400, nullptr); // once it rests
    if (m == WM_TIMER) { KillTimer(h, 1); report_place(); return 0; }
    if (m == WM_DPICHANGED) {
        const RECT *r = (const RECT *)l;
        if (!g_placing) SetWindowPos(h, nullptr, r->left, r->top, r->right - r->left, r->bottom - r->top, SWP_NOZORDER | SWP_NOACTIVATE);
        return 0;
    }
    if (m == WM_NCCALCSIZE && w && g_own_bar) { // keep Windows' borders, drop its title bar
        RECT &r = ((NCCALCSIZE_PARAMS *)l)->rgrc[0];
        const LONG top = r.top;
        const LRESULT res = DefWindowProcW(h, m, w, l);
        const UINT dpi = GetDpiForWindow(h);
        r.top = top + (IsZoomed(h) ? GetSystemMetricsForDpi(SM_CYSIZEFRAME, dpi) + GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi) : 0);
        return res;
    }
    if (m == WM_NCHITTEST && g_own_bar) {
        const LRESULT hit = DefWindowProcW(h, m, w, l);
        RECT r; GetWindowRect(h, &r);
        const int x = (short)LOWORD(l), y = (short)HIWORD(l), corner = grip() * 4;
        if (hit != HTCLIENT || y >= r.top + grip()) return hit;
        return x < r.left + corner ? HTTOPLEFT : x >= r.right - corner ? HTTOPRIGHT : HTTOP;
    }
    if (m == WM_GETMINMAXINFO) { ((MINMAXINFO *)l)->ptMinTrackSize = {MulDiv(320, GetDpiForWindow(h), 96), MulDiv(420, GetDpiForWindow(h), 96)}; return 0; }
    return DefWindowProcW(h, m, w, l);
}

LRESULT CALLBACK hidden_proc(HWND h, UINT m, WPARAM w, LPARAM l) {
    switch (m) {
        case WM_BM_FULL: set_full(w != 0, (int)l); return 0;
        case WM_BM_TITLE: { std::wstring t; { std::lock_guard<std::mutex> g(g_lock); t = g_caption; } SetWindowTextW(g_win, t.c_str()); return 0; }
        case WM_BM_TOP: g_top = w != 0; SetWindowPos(g_win, g_top ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE); return 0;
        case WM_BM_PANEL:
            g_panel_wanted = w == 2 ? !g_panel_wanted : w != 0;
            if (g_panel_wanted) open_panel_view();
            if (g_panel_wanted && !g_drawn) { g_since = GetTickCount64(); SetTimer(g_cover, 1, 15, nullptr); }
            ShowWindow(g_panel, !g_panel_wanted ? SW_HIDE : g_open_max ? SW_SHOWMAXIMIZED : IsIconic(g_panel) ? SW_RESTORE : SW_SHOW);
            if (g_panel_wanted) g_open_max = false;
            if (g_panel_wanted) SetForegroundWindow(g_panel);
            if (g_ctl) g_ctl->put_IsVisible(g_panel_wanted || !g_drawn);
            return 0;
        case WM_BM_PREPARE: open_panel_view(); return 0;
        case WM_BM_DRAWN:
            if (g_drawn) return 0;
            g_drawn = true;
            DestroyWindow(g_cover); g_cover = nullptr;
            if (g_ctl) g_ctl->put_IsVisible(g_panel_wanted);
            return 0;
        case WM_BM_PLACE: place_panel(g_place_want, g_place_max); return 0;
        case WM_BM_WINDOW: SendMessageW(g_panel, WM_SYSCOMMAND, w == 0 ? SC_CLOSE : w == 1 ? SC_MINIMIZE : IsZoomed(g_panel) ? SC_RESTORE : SC_MAXIMIZE, 0); return 0;
        case WM_BM_VIEW:
            g_zoom = (int)w;
            if (g_ctl) g_ctl->put_ZoomFactor(g_zoom / 100.0);
            SetWindowPos(g_panel, l ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
            return 0;
        case WM_BM_FRAME: {
            const BOOL dark = w != 0;
            DwmSetWindowAttribute(g_panel, 20, &dark, sizeof dark);
            back_color();
            RedrawWindow(g_panel, nullptr, nullptr, RDW_INVALIDATE | RDW_ERASE | RDW_NOCHILDREN);
            return 0;
        }
        case WM_BM_SEND: {
            std::deque<std::string> out;
            { std::lock_guard<std::mutex> g(g_lock); out.swap(g_sends); }
            if (g_web) for (auto &s : out) g_web->PostWebMessageAsJson(bm::wide(s).c_str());
            return 0;
        }
        case bm::WM_BM_BROWSER: bm::browser_host_message(w); return 0;
        case WM_BM_STOP: return 0; // only wakes the loop, which checks g_stop
    }
    return DefWindowProcW(h, m, w, l);
}

// Ends the browser with us, even after a crash. One left behind keeps its folder
// busy, and the next start would wait for it with an empty settings window.
HANDLE g_job;
void tie_browser(bool on) {
    if (!g_job) g_job = CreateJobObjectW(nullptr, nullptr);
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION l{};
    l.BasicLimitInformation.LimitFlags = on ? JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE | JOB_OBJECT_LIMIT_SILENT_BREAKAWAY_OK : 0;
    SetInformationJobObject(g_job, JobObjectExtendedLimitInformation, &l, sizeof l);
    UINT32 id = 0;
    if (!on || !g_web || FAILED(g_web->get_BrowserProcessId(&id))) return;
    if (HANDLE p = OpenProcess(PROCESS_SET_QUOTA | PROCESS_TERMINATE, FALSE, id)) { AssignProcessToJobObject(g_job, p); CloseHandle(p); }
}

// Handles messages until the process ends, `done` says so or the time is up.
void pump(HANDLE process, DWORD ms, bool (*done)()) {
    const ULONGLONG end = GetTickCount64() + ms;
    while (!done()) {
        const ULONGLONG now = GetTickCount64();
        if (now >= end) return;
        const DWORD n = process ? 1 : 0;
        if (MsgWaitForMultipleObjectsEx(n, &process, (DWORD)std::min<ULONGLONG>(end - now, 50), QS_ALLINPUT, MWMO_INPUTAVAILABLE) == WAIT_OBJECT_0 && n) return;
        MSG m;
        while (PeekMessageW(&m, nullptr, 0, 0, PM_REMOVE)) { TranslateMessage(&m); DispatchMessageW(&m); }
    }
}

void host_main(int w, int h, HANDLE ready) {
    CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    // Windows.UI.Composition, used by browser overlays, needs a dispatcher queue.
    ComPtr<ABI::Windows::System::IDispatcherQueueController> queue;
    DispatcherQueueOptions qo{sizeof qo, DQTYPE_THREAD_CURRENT, DQTAT_COM_STA};
    CreateDispatcherQueueController(qo, &queue);
    HINSTANCE inst = GetModuleHandleW(nullptr);
    auto reg = [&](const wchar_t *name, WNDPROC p, UINT style, COLORREF back = DARK) {
        WNDCLASSEXW c{sizeof c};
        c.style = style; c.lpfnWndProc = p; c.hInstance = inst; c.lpszClassName = name;
        c.hCursor = LoadCursorW(nullptr, IDC_ARROW); c.hbrBackground = CreateSolidBrush(back);
        c.hIcon = c.hIconSm = LoadIconW(inst, MAKEINTRESOURCEW(1));
        RegisterClassExW(&c);
    };
    reg(L"BloodmilkOutput", main_proc, CS_DBLCLKS | CS_HREDRAW | CS_VREDRAW); reg(L"BloodmilkPanel", panel_proc, 0, BAR); reg(L"BloodmilkHost", hidden_proc, 0); reg(L"BloodmilkCover", cover_proc, 0);
    g_hidden = CreateWindowExW(0, L"BloodmilkHost", L"", 0, 0, 0, 0, 0, HWND_MESSAGE, nullptr, inst, nullptr);
    RECT r{0, 0, w, h};
    AdjustWindowRect(&r, WS_OVERLAPPEDWINDOW, FALSE);
    g_win = CreateWindowExW(0, L"BloodmilkOutput", g_title.c_str(), WS_OVERLAPPEDWINDOW, CW_USEDEFAULT, CW_USEDEFAULT, r.right - r.left, r.bottom - r.top, nullptr, nullptr, inst, nullptr);
    g_panel = CreateWindowExW(0, L"BloodmilkPanel", (g_title + L" controls").c_str(), WS_OVERLAPPEDWINDOW, 0, 0, 800, 600, nullptr, nullptr, inst, nullptr);
    g_cover = CreateWindowExW(0, L"BloodmilkCover", L"", WS_CHILD | WS_VISIBLE | WS_CLIPSIBLINGS, 0, 0, 800, 600, g_panel, nullptr, inst, nullptr);
    place_panel({}, false);
    { RECT c; GetClientRect(g_panel, &c); MoveWindow(g_cover, 0, 0, c.right, c.bottom, FALSE); }
    BOOL dark = TRUE;
    DwmSetWindowAttribute(g_win, 20 /* DWMWA_USE_IMMERSIVE_DARK_MODE */, &dark, sizeof dark);
    DwmSetWindowAttribute(g_panel, 20, &dark, sizeof dark);
    DragAcceptFiles(g_win, TRUE);
    SetTimer(g_win, 1, 500, nullptr);
    read_refresh();
    // Hidden from the desktop until it has been painted, so not even one white frame shows.
    BOOL cloak = TRUE;
    DwmSetWindowAttribute(g_win, DWMWA_CLOAK, &cloak, sizeof cloak);
    ShowWindow(g_win, SW_SHOWNORMAL);
    UpdateWindow(g_win);
    cloak = FALSE;
    DwmSetWindowAttribute(g_win, DWMWA_CLOAK, &cloak, sizeof cloak);
    SetEvent(ready);
    MSG m;
    // A flag, not WM_QUIT: capture tools that hook this thread can swallow messages.
    while (!g_stop) {
        const BOOL r = GetMessageW(&m, nullptr, 0, 0);
        if (r < 0) break;
        if (r) { TranslateMessage(&m); DispatchMessageW(&m); }
    }
    ShowWindow(g_panel, SW_HIDE); ShowWindow(g_win, SW_HIDE);
    if (g_opening) pump(nullptr, 3000, [] { return !g_opening; }); // closing it half made leaves its processes behind
    HANDLE browser = nullptr;
    if (g_web) { UINT32 id = 0; g_web->get_BrowserProcessId(&id); browser = id ? OpenProcess(SYNCHRONIZE, FALSE, id) : nullptr; }
    bm::browser_host_stop();
    if (g_ctl) g_ctl->Close();
    g_web.Reset(); g_ctl.Reset();
    bm::webview_release();
    // The next start would wait for a browser that is still on its way out.
    if (g_job) tie_browser(false); // a second Bloodmilk may be using it too
    if (browser) { pump(browser, 3000, [] { return false; }); CloseHandle(browser); }
    DestroyWindow(g_panel); DestroyWindow(g_win); DestroyWindow(g_hidden);
    CoUninitialize();
}
} // namespace

namespace bm {
int fail(const std::string &why) { std::lock_guard<std::mutex> g(g_lock); g_error = why; return -1; }
void post_event(char kind, const std::string &body) {
    std::lock_guard<std::mutex> g(g_lock);
    if (g_events.size() < 4096) g_events.push_back(kind + body);
}
HWND main_window() { return g_win; }
void picture_started() { g_picture = true; }
HWND host_hidden_window() { return g_hidden; }
std::wstring data_dir() { return g_data; }
} // namespace bm

extern "C" {
int32_t bm_last_error(uint8_t *out, size_t cap) { std::lock_guard<std::mutex> g(g_lock); return bm::give(g_error, out, cap); }

int32_t bm_host_start(const uint8_t *title, size_t tn, const uint8_t *data, size_t dn, const uint8_t *ui, size_t un, int32_t w, int32_t h) {
    g_title = bm::wide(bm::str(title, tn)); g_data = bm::wide(bm::str(data, dn)); g_ui = bm::wide(bm::str(ui, un));
    HANDLE ready = CreateEventW(nullptr, TRUE, FALSE, nullptr);
    g_thread = std::thread(host_main, w, h, ready);
    WaitForSingleObject(ready, 10000);
    CloseHandle(ready);
    return g_win ? 0 : bm::fail("The window could not be created");
}
void bm_host_stop(void) {
    if (!g_thread.joinable()) return;
    g_stop = true;
    do PostMessageW(g_hidden, WM_BM_STOP, 0, 0); // again until it is noticed
    while (WaitForSingleObject((HANDLE)g_thread.native_handle(), 100) == WAIT_TIMEOUT);
    g_thread.join();
}
int32_t bm_host_poll(uint8_t *out, size_t cap) {
    std::lock_guard<std::mutex> g(g_lock);
    while (!g_events.empty()) {
        std::string e = std::move(g_events.front());
        g_events.pop_front();
        int32_t n = bm::give(e, out, cap);
        if (n > 0) return n; // an oversized event is dropped rather than blocking the queue
    }
    return 0;
}
void bm_host_fullscreen(int32_t on, int32_t monitor) { PostMessageW(g_hidden, WM_BM_FULL, on, monitor); }
void bm_host_topmost(int32_t on) { PostMessageW(g_hidden, WM_BM_TOP, on, 0); }
void bm_host_title(const uint8_t *text, size_t len) {
    { std::lock_guard<std::mutex> g(g_lock); g_caption = bm::wide(bm::str(text, len)); }
    PostMessageW(g_hidden, WM_BM_TITLE, 0, 0);
}
int32_t bm_host_monitors(void) { return GetSystemMetrics(SM_CMONITORS); }
int32_t bm_host_refresh(void) { return g_hz; }
void bm_panel_show(int32_t on) { PostMessageW(g_hidden, WM_BM_PANEL, on, 0); }
void bm_panel_place(int32_t x, int32_t y, int32_t w, int32_t h, int32_t maximized) {
    g_place_want = {x, y, x + w, y + h}; g_place_max = maximized != 0;
    SendMessageW(g_hidden, WM_BM_PLACE, 0, 0);
}
void bm_panel_view(int32_t percent, int32_t topmost) { PostMessageW(g_hidden, WM_BM_VIEW, percent, topmost); }
void bm_panel_frame(int32_t dark, int32_t bar, int32_t back) {
    auto ref = [](int32_t c) { return RGB(c >> 16 & 255, c >> 8 & 255, c & 255); };
    g_bar = ref(bar); g_back = ref(back);
    PostMessageW(g_hidden, WM_BM_FRAME, dark, 0);
}
void bm_panel_prepare(void) { PostMessageW(g_hidden, WM_BM_PREPARE, 0, 0); }
void bm_panel_drawn(void) { PostMessageW(g_hidden, WM_BM_DRAWN, 0, 0); }
void bm_panel_window(int32_t action) { PostMessageW(g_hidden, WM_BM_WINDOW, action, 0); }
void bm_panel_send(const uint8_t *json, size_t len) {
    { std::lock_guard<std::mutex> g(g_lock); if (g_sends.size() > 256) g_sends.pop_front(); g_sends.push_back(bm::str(json, len)); }
    PostMessageW(g_hidden, WM_BM_SEND, 0, 0);
}
}
