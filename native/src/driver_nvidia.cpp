// Reads NVIDIA's per-program frame limit, so the app can explain a frame rate it
// cannot exceed. Never writes driver settings. Struct layouts are from the
// public NVAPI headers (NVDRS_SETTING_V1, NVDRS_APPLICATION_V1).
#include "internal.h"

namespace {
using Fn = void *(__cdecl *)(uint32_t);
constexpr uint32_t FRAME_LIMIT = 0x10835002; // FRL_FPS_ID
struct Setting {
    uint32_t version; uint16_t name[2048]; uint32_t id, type, location, is_predefined, has_predefined;
    uint32_t predefined; uint8_t pad1[4096]; uint32_t current; uint8_t pad2[4096];
};
struct Application { uint32_t version, predefined; uint16_t app[2048], friendly[2048], launcher[2048]; };
static_assert(sizeof(Setting) == 12320 && sizeof(Application) == 12296, "NVAPI layout");
} // namespace

extern "C" int32_t bm_driver_limit(void) {
    static HMODULE dll = LoadLibraryExW(L"nvapi64.dll", nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    static Fn query = dll ? (Fn)GetProcAddress(dll, "nvapi_QueryInterface") : nullptr;
    if (!query) return 0;
    auto init = (int(__cdecl *)())query(0x0150E828);
    auto create = (int(__cdecl *)(void **))query(0x0694D52E);
    auto load = (int(__cdecl *)(void *))query(0x375DBD6B);
    auto destroy = (int(__cdecl *)(void *))query(0xDAD9CFF8);
    auto global = (int(__cdecl *)(void *, void **))query(0x617BFF9F);
    auto find = (int(__cdecl *)(void *, uint16_t *, void **, Application *))query(0xEEE566B2);
    auto get = (int(__cdecl *)(void *, void *, uint32_t, Setting *))query(0x73BF8338);
    if (!init || !create || !load || !destroy || !global || !find || !get || init()) return 0;
    void *session = nullptr;
    if (create(&session)) return 0;
    int32_t limit = 0;
    if (!load(session)) {
        auto read = [&](void *profile, int32_t &out) {
            static Setting s; // 12 KB, and only the main thread calls this
            s = {};
            s.version = (uint32_t)sizeof s | 0x10000;
            if (get(session, profile, FRAME_LIMIT, &s)) return false;
            out = (int32_t)(s.current & 0x3ff);
            return true;
        };
        static uint16_t path[2048];
        static Application app;
        wchar_t exe[2048] = {};
        GetModuleFileNameW(nullptr, exe, 2047);
        memcpy(path, exe, sizeof path);
        app = {};
        app.version = (uint32_t)sizeof app | 0x10000;
        void *profile = nullptr;
        const bool own = !find(session, path, &profile, &app) && read(profile, limit); // the program's own setting wins
        if (!own && !global(session, &profile)) read(profile, limit);
    }
    destroy(session);
    return limit;
}
