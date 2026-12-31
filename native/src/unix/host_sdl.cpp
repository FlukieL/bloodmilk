// The picture window on macOS and Linux, through SDL. macOS allows windows on the
// main thread only, so there is no second thread here: bm_host_poll does the work.
// Android uses it too, with fingers in place of a mouse.
#include "../internal.h"
#include <SDL3/SDL.h>
#include <SDL3/SDL_vulkan.h>
#include <deque>
#include <mutex>

namespace {
std::string g_data;
std::mutex g_lock;
std::deque<std::string> g_events;
std::string g_error;
SDL_Window *g_win;
bool g_full, g_cursor_hidden, g_lost;
SDL_Rect g_before; // where the window was before full screen
Uint64 g_moved;
struct { Uint64 since = 0; float x = 0, y = 0; } g_press; // a finger that may turn out to be holding still

std::string key_name(SDL_Keycode k) {
    switch (k) {
        case SDLK_ESCAPE: return "Escape"; case SDLK_SPACE: return "Space"; case SDLK_LEFT: return "Left"; case SDLK_RIGHT: return "Right";
        case SDLK_UP: return "Up"; case SDLK_DOWN: return "Down"; case SDLK_TAB: return "Tab"; case SDLK_RETURN: case SDLK_KP_ENTER: return "Enter";
        case SDLK_BACKSPACE: return "Backspace"; case SDLK_PAGEUP: return "PageUp"; case SDLK_PAGEDOWN: return "PageDown"; case SDLK_HOME: return "Home";
        case SDLK_END: return "End"; case SDLK_INSERT: return "Insert"; case SDLK_DELETE: return "Delete"; case SDLK_PAUSE: return "Pause";
        case SDLK_KP_0: return "Num0";
    }
    // The control panel names keys the same way (keyName in panel.js).
    if (k >= SDLK_KP_1 && k <= SDLK_KP_9) return "Num" + std::to_string(k - SDLK_KP_1 + 1);
    if (k >= SDLK_F1 && k <= SDLK_F12) return "F" + std::to_string(k - SDLK_F1 + 1);
    if (k >= SDLK_F13 && k <= SDLK_F24) return "F" + std::to_string(k - SDLK_F13 + 13);
    if (k >= 'a' && k <= 'z') return std::string(1, (char)(k - 32));
    if (k > 32 && k < 127) return std::string(1, (char)k);
    return "";
}

void show_cursor() {
    g_moved = SDL_GetTicks();
    if (g_cursor_hidden) { g_cursor_hidden = false; SDL_ShowCursor(); }
}

// X11 can report one click twice within a millisecond, which would close the settings
// again at once and make a double click of a single one. So SDL's own count is no use here.
void click(const SDL_MouseButtonEvent &b) {
    static Uint64 last[2][8]; static float x, y;
    if (b.button > 7) return;
    Uint64 &t = last[b.down][b.button];
    const Uint64 gap = b.timestamp - t; const bool first = !t;
    if (!first && gap < SDL_MS_TO_NS(30)) return;
    t = b.timestamp;
    if (b.button == SDL_BUTTON_RIGHT && !b.down) bm::post_event('K', "RightClick");
#ifdef __ANDROID__
    return; // a finger counts as a left click too, but taps are for the controls in Controls.java
#endif
    if (b.button != SDL_BUTTON_LEFT || !b.down) return;
    if (!first && gap < SDL_MS_TO_NS(500) && SDL_fabsf(b.x - x) + SDL_fabsf(b.y - y) < 12) { bm::post_event('K', "DoubleClick"); t = 0; }
    x = b.x; y = b.y;
}

void handle(const SDL_Event &e) {
    const SDL_WindowID me = SDL_GetWindowID(g_win);
    switch (e.type) {
        case SDL_EVENT_QUIT: bm::post_event('Q', ""); break;
        case SDL_EVENT_WINDOW_CLOSE_REQUESTED: if (e.window.windowID == me) bm::post_event('Q', ""); break;
        case SDL_EVENT_KEY_DOWN: {
            if (e.key.mod & SDL_KMOD_GUI) break; // the system's own shortcuts
            const std::string k = key_name(e.key.key);
            if (!k.empty()) bm::post_event(e.key.repeat ? 'R' : 'K', std::string(e.key.mod & SDL_KMOD_CTRL ? "Ctrl+" : "") + (e.key.mod & SDL_KMOD_SHIFT ? "Shift+" : "") + (e.key.mod & SDL_KMOD_ALT ? "Alt+" : "") + k);
            break;
        }
        case SDL_EVENT_MOUSE_BUTTON_DOWN: case SDL_EVENT_MOUSE_BUTTON_UP: click(e.button); break;
        case SDL_EVENT_MOUSE_MOTION: show_cursor(); break;
        case SDL_EVENT_FINGER_DOWN: g_press = {SDL_GetTicks(), e.tfinger.x, e.tfinger.y}; break;
        case SDL_EVENT_FINGER_MOTION: if (SDL_fabsf(e.tfinger.x - g_press.x) + SDL_fabsf(e.tfinger.y - g_press.y) > 0.03f) g_press.since = 0; break;
        case SDL_EVENT_FINGER_UP: case SDL_EVENT_FINGER_CANCELED: g_press.since = 0; break;
        case SDL_EVENT_DID_ENTER_FOREGROUND: g_lost = true; break;
        case SDL_EVENT_DROP_FILE: if (e.drop.data) bm::post_event('D', e.drop.data); break;
    }
}
} // namespace

namespace bm {
int fail(const std::string &why) { std::lock_guard<std::mutex> g(g_lock); g_error = why; return -1; }
void post_event(char kind, const std::string &body) {
    std::lock_guard<std::mutex> g(g_lock);
    if (g_events.size() < 4096) g_events.push_back(kind + body);
}
void picture_started() {}
std::string app_data() { return g_data; }
bool picture_full() { return g_full; }
bool surface_lost() {
#ifdef __ANDROID__
    const bool was = g_lost; g_lost = false; return was;
#else
    return false;
#endif
}
void *vulkan_loader() { return (void *)SDL_Vulkan_GetVkGetInstanceProcAddr(); }
const char *const *surface_extensions(uint32_t *n) { return SDL_Vulkan_GetInstanceExtensions(n); }
bool make_surface(void *instance, void *surface) {
    if (SDL_Vulkan_CreateSurface(g_win, (VkInstance)instance, nullptr, (VkSurfaceKHR *)surface)) return true;
    fail(std::string("Vulkan window surface failed: ") + SDL_GetError());
    return false;
}
void window_size(int *w, int *h) {
    if (SDL_GetWindowFlags(g_win) & SDL_WINDOW_MINIMIZED) *w = *h = 0;
    else SDL_GetWindowSizeInPixels(g_win, w, h);
}
} // namespace bm

extern "C" {
int32_t bm_last_error(uint8_t *out, size_t cap) { std::lock_guard<std::mutex> g(g_lock); return bm::give(g_error, out, cap); }

int32_t bm_host_poll(uint8_t *out, size_t cap) {
    bool more;
    { std::lock_guard<std::mutex> g(g_lock); more = !g_events.empty(); }
    if (!more) { // the app polls until nothing is left, so this runs once a frame
        SDL_Event e;
        while (SDL_PollEvent(&e)) handle(e);
        bm::panel_pump(); bm::preview_pump();
        if (g_press.since && SDL_GetTicks() - g_press.since > 600) { g_press.since = 0; bm::post_event('K', "RightClick"); }
        if (g_full && !g_cursor_hidden && SDL_GetTicks() - g_moved > 2500 && SDL_GetMouseFocus() == g_win) { g_cursor_hidden = true; SDL_HideCursor(); }
    }
    std::lock_guard<std::mutex> g(g_lock);
    while (!g_events.empty()) {
        std::string e = std::move(g_events.front());
        g_events.pop_front();
        int32_t n = bm::give(e, out, cap);
        if (n > 0) return n; // an oversized event is dropped rather than blocking the queue
    }
    return 0;
}

void bm_host_fullscreen(int32_t on, int32_t monitor) {
#ifdef __ANDROID__
    return; // always
#endif
    if (on) {
        if (!g_full) { SDL_GetWindowPosition(g_win, &g_before.x, &g_before.y); SDL_GetWindowSize(g_win, &g_before.w, &g_before.h); }
        int n = 0;
        SDL_DisplayID *all = SDL_GetDisplays(&n);
        if (all && monitor >= 0 && monitor < n && all[monitor] != SDL_GetDisplayForWindow(g_win)) {
            if (g_full) { SDL_SetWindowFullscreen(g_win, false); SDL_SyncWindow(g_win); }
            SDL_SetWindowPosition(g_win, SDL_WINDOWPOS_CENTERED_DISPLAY(all[monitor]), SDL_WINDOWPOS_CENTERED_DISPLAY(all[monitor]));
            SDL_SyncWindow(g_win);
        }
        SDL_free(all);
        show_cursor();
        SDL_SetWindowFullscreen(g_win, true);
    } else if (g_full) {
        SDL_SetWindowFullscreen(g_win, false);
        SDL_SyncWindow(g_win);
        SDL_SetWindowSize(g_win, g_before.w, g_before.h);
        SDL_SetWindowPosition(g_win, g_before.x, g_before.y);
        show_cursor();
    }
    g_full = on != 0;
}
void bm_host_topmost(int32_t on) { SDL_SetWindowAlwaysOnTop(g_win, on != 0); }
void bm_host_title(const uint8_t *text, size_t len) { SDL_SetWindowTitle(g_win, bm::str(text, len).c_str()); }
int32_t bm_host_monitors(void) { int n = 0; SDL_free(SDL_GetDisplays(&n)); return n; }
int32_t bm_host_refresh(void) {
    const SDL_DisplayMode *m = SDL_GetCurrentDisplayMode(SDL_GetDisplayForWindow(g_win));
    if (!m || m->refresh_rate < 2) return 60000;
    return m->refresh_rate_numerator && m->refresh_rate_denominator ? (int32_t)(1000ll * m->refresh_rate_numerator / m->refresh_rate_denominator) : (int32_t)(m->refresh_rate * 1000);
}

// The panel half, in panel_gtk.cpp and panel_mac.mm.
void bm_panel_start(const char *title, const char *ui_dir);
void bm_panel_stop(void);

int32_t bm_host_start(const uint8_t *title, size_t tn, const uint8_t *data, size_t dn, const uint8_t *ui, size_t un, int32_t w, int32_t h) {
    const std::string name = bm::str(title, tn);
    std::string dir = bm::str(ui, un);
    g_data = bm::str(data, dn);
    for (std::string *s : {&dir, &g_data}) for (char &c : *s) if (c == '\\') c = '/'; // main.blood asks for Windows' way of writing paths
    SDL_SetAppMetadata(name.c_str(), nullptr, "uk.co.lukeharper.bloodmilk");
    SDL_SetHint(SDL_HINT_MAC_CTRL_CLICK_EMULATE_RIGHT_CLICK, "1");
    SDL_SetHint(SDL_HINT_VIDEO_ALLOW_SCREENSAVER, "0");
    SDL_SetHint(SDL_HINT_QUIT_ON_LAST_WINDOW_CLOSE, "0");
#ifdef __APPLE__
    // MoltenVK is shipped inside the app, so nothing has to be installed.
    SDL_SetHint(SDL_HINT_VULKAN_LIBRARY, (std::string(SDL_GetBasePath()) + "../Frameworks/libMoltenVK.dylib").c_str());
#endif
    if (!SDL_Init(SDL_INIT_VIDEO)) return bm::fail(std::string("The window could not be created: ") + SDL_GetError());
    g_win = SDL_CreateWindow(name.c_str(), w, h, SDL_WINDOW_VULKAN | SDL_WINDOW_RESIZABLE | SDL_WINDOW_HIGH_PIXEL_DENSITY);
    if (!g_win) return bm::fail(std::string("The window could not be created: ") + SDL_GetError());
#ifdef __ANDROID__
    SDL_SetWindowFullscreen(g_win, true);
#endif
    show_cursor();
    bm_panel_start((name + " controls").c_str(), dir.c_str());
    return 0;
}
void bm_host_stop(void) {
    bm_panel_stop();
    if (g_win) SDL_DestroyWindow(g_win);
    g_win = nullptr;
    SDL_Quit();
}
}
