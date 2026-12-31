// Shared between the native sources only.
#pragma once
#include <cstdint>
#include <cstring>
#include <string>
#include <vector>
#include "bm_native.h"
#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#endif

namespace bm {
int fail(const std::string &why);           // records the error, returns -1
void post_event(char kind, const std::string &body);
void wake_host();
void picture_started();                    // the GPU owns the picture window from now on

inline std::string str(const uint8_t *p, size_t n) { return p && n ? std::string((const char *)p, n) : std::string(); }
// Paths are UTF-16 on Windows and UTF-8 elsewhere.
#ifdef _WIN32
using Path = std::wstring;
HWND main_window();
std::wstring data_dir();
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
inline Path to_path(const std::string &s) { return wide(s); }
#else
using Path = std::string;
inline Path to_path(const std::string &s) { return s; }
#endif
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
bool save_png(const Path &path, int w, int h, const uint8_t *bgra);

#ifdef _WIN32
// Runs on the host thread.
struct HostHooks { void (*start)(HWND); void (*stop)(); };
void browser_host_message(WPARAM slot);
void browser_host_stop();
constexpr UINT WM_BM_BROWSER = WM_APP + 20;
HWND host_hidden_window();
#else
// What gpu_vulkan.cpp needs from the window, in host_sdl.cpp.
void *vulkan_loader();                     // vkGetInstanceProcAddr, or null
const char *const *surface_extensions(uint32_t *count);
bool make_surface(void *instance, void *surface); // VkInstance, VkSurfaceKHR *
void window_size(int *w, int *h);          // in pixels, 0 while minimised
bool surface_lost();                       // true once after Android has replaced the window
bool picture_full();                       // whether the picture fills the screen
void panel_pump();                         // lets the control panel work, once a frame
std::string app_data();                    // where the settings are
void preview_pump();                       // passes on a finished preview, once a frame
void panel_said(const std::string &s);     // JSON, or a file as "\1name\1base64"
std::vector<uint8_t> jpeg(int w, int h, const uint8_t *bgra); // empty when it fails, any thread
#endif
} // namespace bm
