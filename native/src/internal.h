// Shared between the native sources only.
#pragma once
#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <cstdint>
#include <cstring>
#include <string>
#include "bm_native.h"

namespace bm {
int fail(const std::string &why);           // records the error, returns -1
void post_event(char kind, const std::string &body);
HWND main_window();
std::wstring data_dir();
void wake_host();
void picture_started();                    // the GPU owns the picture window from now on

inline std::string str(const uint8_t *p, size_t n) { return p && n ? std::string((const char *)p, n) : std::string(); }
inline std::wstring wide(const std::string &s) {
    if (s.empty()) return {};
    int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0);
    std::wstring w(n, L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), &w[0], n);
    return w;
}
inline std::string utf8(const std::wstring &w) {
    if (w.empty()) return {};
    int n = WideCharToMultiByte(CP_UTF8, 0, w.data(), (int)w.size(), nullptr, 0, nullptr, nullptr);
    std::string s(n, '\0');
    WideCharToMultiByte(CP_UTF8, 0, w.data(), (int)w.size(), &s[0], n, nullptr, nullptr);
    return s;
}
inline int32_t give(const std::string &s, uint8_t *out, size_t cap) {
    if (!out || s.size() > cap) return -1;
    memcpy(out, s.data(), s.size());
    return (int32_t)s.size();
}

// Upload with a source row pitch, for bitmaps and browser frames.
int gpu_upload_rows(int32_t id, const void *src, size_t pitch);
// Makes a JPEG on another thread and sends it to the panel. Skipped while one is being made.
void send_preview(int w, int h, const uint8_t *bgra);
void stop_preview();
bool save_png(const std::wstring &path, int w, int h, const uint8_t *bgra);

// Runs on the host thread.
struct HostHooks { void (*start)(HWND); void (*stop)(); };
void browser_host_message(WPARAM slot);
void browser_host_stop();
constexpr UINT WM_BM_BROWSER = WM_APP + 20;
HWND host_hidden_window();
} // namespace bm
