// What the control panels of macOS, Linux and Android share: the preview of the picture,
// and files chosen in the page or dropped on it.
#include "../internal.h"
#include <condition_variable>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <mutex>
#include <thread>

namespace {
std::thread g_maker; std::mutex g_lock; std::condition_variable g_work;
std::vector<uint8_t> g_next; int g_w, g_h; bool g_busy, g_stop; std::string g_ready;

const char *const ABC = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
std::string encode(const std::vector<uint8_t> &p) {
    std::string s; s.reserve((p.size() + 2) / 3 * 4);
    for (size_t i = 0, n = p.size(); i < n; i += 3) {
        const uint32_t v = p[i] << 16 | (i + 1 < n ? p[i + 1] << 8 : 0) | (i + 2 < n ? p[i + 2] : 0);
        s += ABC[v >> 18]; s += ABC[v >> 12 & 63]; s += i + 1 < n ? ABC[v >> 6 & 63] : '='; s += i + 2 < n ? ABC[v & 63] : '=';
    }
    return s;
}
std::string decode(const char *p, size_t n) {
    uint8_t of[256]; memset(of, 255, sizeof of);
    for (int i = 0; i < 64; i++) of[(uint8_t)ABC[i]] = (uint8_t)i;
    std::string s; s.reserve(n / 4 * 3);
    uint32_t v = 0; int bits = 0;
    for (size_t i = 0; i < n && of[(uint8_t)p[i]] != 255; i++) {
        v = v << 6 | of[(uint8_t)p[i]]; bits += 6;
        if (bits >= 8) { bits -= 8; s += (char)(v >> bits & 255); }
    }
    return s;
}
void maker() {
    std::vector<uint8_t> px;
    std::unique_lock<std::mutex> l(g_lock);
    for (;;) {
        g_work.wait(l, [] { return g_stop || !g_next.empty(); });
        if (g_stop) return;
        px.swap(g_next); g_next.clear();
        const int w = g_w, h = g_h;
        l.unlock();
        const std::vector<uint8_t> j = bm::jpeg(w, h, px.data());
        std::string s = j.empty() ? std::string() : "{\"t\":\"preview\",\"jpg\":\"" + encode(j) + "\"}";
        l.lock();
        g_ready = std::move(s);
        g_busy = false;
    }
}
// The page cannot say where a file is, so it sends what is in it, and Bloodmilk keeps a copy.
void keep(const std::string &name, const std::string &data) {
    namespace fs = std::filesystem;
    std::string safe;
    for (char c : name) safe += (uint8_t)c < 32 || strchr("/\\:*?\"<>|", c) ? '_' : c;
    if (safe.empty() || safe[0] == '.') safe = "file" + safe;
    std::error_code e;
    const fs::path dir = fs::path(bm::app_data()) / "added", whole = safe;
    fs::create_directories(dir, e);
    fs::path to = dir / whole;
    for (int i = 2; fs::exists(to, e); i++) {
        std::ifstream f(to, std::ios::binary);
        if (fs::file_size(to, e) == data.size() && std::string(std::istreambuf_iterator<char>(f), {}) == data) break; // the same one again
        to = dir / (whole.stem().string() + " " + std::to_string(i) + whole.extension().string());
    }
    std::ofstream f(to, std::ios::binary);
    f.write(data.data(), (std::streamsize)data.size());
    f.close();
    if (f) bm::post_event('D', to.string());
}
} // namespace

void bm::send_preview(int w, int h, const uint8_t *bgra) {
    std::lock_guard<std::mutex> l(g_lock);
    if (g_busy) return;
    if (!g_maker.joinable()) { g_stop = false; g_maker = std::thread(maker); }
    g_next.assign(bgra, bgra + (size_t)w * h * 4); g_w = w; g_h = h;
    g_busy = true;
    g_work.notify_one();
}
void bm::preview_pump() {
    std::string s;
    { std::lock_guard<std::mutex> l(g_lock); s.swap(g_ready); }
    if (!s.empty()) bm_panel_send((const uint8_t *)s.data(), s.size());
}
void bm::stop_preview() {
    if (!g_maker.joinable()) return;
    { std::lock_guard<std::mutex> l(g_lock); g_stop = true; }
    g_work.notify_one();
    g_maker.join();
    g_busy = false; g_next.clear();
}
void bm::panel_said(const std::string &s) {
    if (s.empty() || s[0] != '\1') { post_event('P', s); return; }
    const size_t end = s.find('\1', 1);
    if (end != std::string::npos) keep(s.substr(1, end - 1), decode(s.data() + end + 1, s.size() - end - 1));
}
