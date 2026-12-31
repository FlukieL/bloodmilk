// Clock, paths, child processes and HTTPS on macOS, Linux and Android.
#include "../internal.h"
#ifdef __ANDROID__
#include <SDL3/SDL_system.h>
#include "../android/java.h"
#else
#include <curl/curl.h>
#endif
#include <fcntl.h>
#include <spawn.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <unistd.h>
#include <climits>
#include <cstdlib>
#include <ctime>
#include <thread>
#include <vector>
#ifdef __APPLE__
#include <mach-o/dyld.h>
#endif

extern char **environ;

namespace {
struct Sha256 {
    uint32_t h[8] = {0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19};
    uint8_t block[64]; uint64_t total = 0;
    static uint32_t ror(uint32_t v, int n) { return v >> n | v << (32 - n); }
    void run() {
        static const uint32_t k[64] = {
            0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
            0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da, 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
            0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
            0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2};
        uint32_t w[64], v[8];
        for (int i = 0; i < 16; i++) w[i] = (uint32_t)block[i * 4] << 24 | block[i * 4 + 1] << 16 | block[i * 4 + 2] << 8 | block[i * 4 + 3];
        for (int i = 16; i < 64; i++) w[i] = w[i - 16] + w[i - 7] + (ror(w[i - 15], 7) ^ ror(w[i - 15], 18) ^ w[i - 15] >> 3) + (ror(w[i - 2], 17) ^ ror(w[i - 2], 19) ^ w[i - 2] >> 10);
        memcpy(v, h, sizeof v);
        for (int i = 0; i < 64; i++) {
            const uint32_t a = v[7] + (ror(v[4], 6) ^ ror(v[4], 11) ^ ror(v[4], 25)) + ((v[4] & v[5]) ^ (~v[4] & v[6])) + k[i] + w[i];
            const uint32_t b = (ror(v[0], 2) ^ ror(v[0], 13) ^ ror(v[0], 22)) + ((v[0] & v[1]) ^ (v[0] & v[2]) ^ (v[1] & v[2]));
            memmove(v + 1, v, 28);
            v[4] += a; v[0] = a + b;
        }
        for (int i = 0; i < 8; i++) h[i] += v[i];
    }
    void add(const void *p, size_t n) { for (size_t i = 0; i < n; i++) { block[total++ % 64] = ((const uint8_t *)p)[i]; if (total % 64 == 0) run(); } }
    std::string hex() {
        const uint64_t bits = total * 8;
        const uint8_t one = 0x80, zero = 0;
        add(&one, 1);
        while (total % 64 != 56) add(&zero, 1);
        for (int i = 7; i >= 0; i--) { const uint8_t b = (uint8_t)(bits >> i * 8); add(&b, 1); }
        std::string s;
        for (uint32_t v : h) { char t[9]; snprintf(t, sizeof t, "%08x", v); s += t; }
        return s;
    }
};

#ifdef __ANDROID__
// Android has no curl for apps, so Java does it. Files are never fetched, because this version does not update itself.
int fetch(const std::string &url, const std::string &path, std::string &body, std::string &sha) {
    if (!path.empty()) return 0;
    const int status = bm::java_fetch(url, body);
    Sha256 h;
    h.add(body.data(), body.size());
    sha = h.hex();
    return status;
}
#else
struct Transfer { std::string body; Sha256 sha; FILE *file = nullptr; };
size_t receive(char *p, size_t, size_t n, void *to) {
    Transfer &t = *(Transfer *)to;
    t.sha.add(p, n);
    if (t.file) return fwrite(p, 1, n, t.file);
    if (t.body.size() + n > 900000) return 0;
    t.body.append(p, n);
    return n;
}

// Returns the HTTP status, or 0 when the transfer failed.
int fetch(const std::string &url, const std::string &path, std::string &body, std::string &sha) {
    CURL *c = curl_easy_init();
    if (!c) return 0;
    Transfer t;
    if (!path.empty() && !(t.file = fopen(path.c_str(), "wb"))) { curl_easy_cleanup(c); return 0; }
    curl_easy_setopt(c, CURLOPT_URL, url.c_str());
    curl_easy_setopt(c, CURLOPT_PROTOCOLS_STR, "https"); // redirects never drop to http
    curl_easy_setopt(c, CURLOPT_REDIR_PROTOCOLS_STR, "https");
    curl_easy_setopt(c, CURLOPT_FOLLOWLOCATION, 1L);
    curl_easy_setopt(c, CURLOPT_USERAGENT, "Bloodmilk");
    curl_easy_setopt(c, CURLOPT_CONNECTTIMEOUT, 10L);
    curl_easy_setopt(c, CURLOPT_LOW_SPEED_LIMIT, 1L); curl_easy_setopt(c, CURLOPT_LOW_SPEED_TIME, 30L);
    curl_easy_setopt(c, CURLOPT_NOSIGNAL, 1L);
    curl_easy_setopt(c, CURLOPT_WRITEFUNCTION, receive); curl_easy_setopt(c, CURLOPT_WRITEDATA, &t);
    const CURLcode r = curl_easy_perform(c);
    long status = 0;
    curl_easy_getinfo(c, CURLINFO_RESPONSE_CODE, &status);
    curl_easy_cleanup(c);
    const bool closed = !t.file || !fclose(t.file);
    body = std::move(t.body); sha = t.sha.hex();
    return r == CURLE_OK && closed ? (int)status : 0;
}
#endif

// Splits a command the way Windows does for our own ones: spaces, and "quotes".
std::vector<std::string> words(const std::string &cmd) {
    std::vector<std::string> out;
    std::string w; bool quoted = false, any = false;
    for (char c : cmd) {
        if (c == '"') { quoted = !quoted; any = true; }
        else if (c == ' ' && !quoted) { if (any) out.push_back(w); w.clear(); any = false; }
        else { w += c; any = true; }
    }
    if (any) out.push_back(w);
    return out;
}
bool spawn(const std::vector<std::string> &args, int output, pid_t &pid) {
    std::vector<char *> v;
    for (auto &a : args) v.push_back((char *)a.c_str());
    if (v.empty()) return false;
    v.push_back(nullptr);
    posix_spawn_file_actions_t f;
    posix_spawn_file_actions_init(&f);
    if (output >= 0) { posix_spawn_file_actions_adddup2(&f, output, 1); posix_spawn_file_actions_adddup2(&f, output, 2); }
    const int r = posix_spawnp(&pid, v[0], &f, nullptr, v.data(), environ);
    posix_spawn_file_actions_destroy(&f);
    return r == 0;
}
int open_with_system(const std::string &what) {
#ifdef __ANDROID__
    return bm::java_open(what) ? 0 : bm::fail("could not open it");
#else
#ifdef __APPLE__
    const char *tool = "/usr/bin/open";
#else
    const char *tool = "xdg-open";
#endif
    pid_t pid;
    if (!spawn({tool, what}, -1, pid)) return bm::fail("could not open it");
    std::thread([pid] { int s; waitpid(pid, &s, 0); }).detach();
    return 0;
#endif
}
} // namespace

extern "C" {
void bm_local_time(int32_t *o, size_t cap) {
    timeval now; tm t;
    gettimeofday(&now, nullptr);
    localtime_r(&now.tv_sec, &t);
    const int32_t v[8] = {t.tm_year + 1900, t.tm_mon + 1, t.tm_mday, t.tm_hour, t.tm_min, t.tm_sec, (int32_t)(now.tv_usec / 1000), t.tm_wday};
    for (size_t i = 0; i < cap && i < 8; i++) o[i] = v[i];
}
#ifdef __ANDROID__
// MainActivity unpacks the app's files here.
int32_t bm_exe_dir(uint8_t *out, size_t cap) { return bm::give(std::string(SDL_GetAndroidInternalStoragePath()) + "/app", out, cap); }
int32_t bm_appdata_dir(uint8_t *out, size_t cap) { return bm::give(SDL_GetAndroidInternalStoragePath(), out, cap); }
#else
int32_t bm_exe_dir(uint8_t *out, size_t cap) {
    char real[PATH_MAX] = {};
#ifdef __APPLE__
    char p[PATH_MAX] = {};
    uint32_t n = sizeof p;
    if (_NSGetExecutablePath(p, &n) || !realpath(p, real)) return -1;
#else
    if (readlink("/proc/self/exe", real, sizeof real - 1) < 1) return -1;
#endif
    std::string s(real);
    s.resize(s.find_last_of('/'));
    const std::string inside = "/Contents/MacOS"; // an app bundle keeps its files in Resources
    if (s.size() > inside.size() && !s.compare(s.size() - inside.size(), inside.size(), inside)) s = s.substr(0, s.size() - 6) + "/Resources";
    return bm::give(s, out, cap);
}
int32_t bm_appdata_dir(uint8_t *out, size_t cap) {
    const char *home = getenv("HOME");
    if (!home) return -1;
#ifdef __APPLE__
    return bm::give(std::string(home) + "/Library/Application Support", out, cap);
#else
    const char *data = getenv("XDG_DATA_HOME");
    return bm::give(data && *data == '/' ? std::string(data) : std::string(home) + "/.local/share", out, cap);
#endif
}
#endif
int32_t bm_run(const uint8_t *cmd, size_t len, uint8_t *out, size_t cap, int32_t *out_len) {
    int fd[2]; pid_t pid;
    if (pipe(fd)) return bm::fail("could not start a helper program");
    fcntl(fd[0], F_SETFD, FD_CLOEXEC); fcntl(fd[1], F_SETFD, FD_CLOEXEC);
    std::vector<std::string> args = words(bm::str(cmd, len));
#ifdef __ANDROID__
    // Android only runs programs that were installed as a library.
    if (!args.empty()) args[0] = bm::java_library_dir() + "/libglslang.so";
#endif
    const bool ok = spawn(args, fd[1], pid);
    close(fd[1]);
    if (!ok) { close(fd[0]); return bm::fail("could not start a helper program"); }
    size_t used = 0;
    char b[4096];
    ssize_t n;
    while ((n = read(fd[0], b, sizeof b)) > 0) { const size_t k = std::min<size_t>((size_t)n, cap - used); memcpy(out + used, b, k); used += k; }
    close(fd[0]);
    int status = 0;
    if (waitpid(pid, &status, 0) < 0) return bm::fail("a helper program was lost");
    *out_len = (int32_t)used;
    return WIFEXITED(status) ? WEXITSTATUS(status) : 1;
}
int32_t bm_launch(const uint8_t *cmd, size_t len) {
    pid_t pid;
    return spawn(words(bm::str(cmd, len)), -1, pid) ? 0 : bm::fail("could not start the program");
}
int32_t bm_open_folder(const uint8_t *path, size_t len) {
    std::string p = bm::str(path, len);
    for (char &c : p) if (c == '\\') c = '/';
    struct stat st;
    if (stat(p.c_str(), &st) || !S_ISDIR(st.st_mode)) return bm::fail("not a folder");
    return open_with_system(p);
}
int32_t bm_open_web(const uint8_t *url, size_t len) {
    const std::string u = bm::str(url, len);
    if (u.rfind("https://", 0)) return bm::fail("not a web address");
    return open_with_system(u);
}
int32_t bm_fetch(int32_t id, const uint8_t *url, size_t un, const uint8_t *path, size_t pn) {
#ifndef __ANDROID__
    static const CURLcode ready = curl_global_init(CURL_GLOBAL_DEFAULT);
    (void)ready;
#endif
    const std::string u = bm::str(url, un), p = bm::str(path, pn);
    std::thread([id, u, p] {
        std::string body, sha;
        const int status = fetch(u, p, body, sha);
        bm::post_event('H', std::to_string(id) + "\n" + std::to_string(status) + "\n" + sha + "\n" + body);
    }).detach();
    return 0;
}
// Bloodmilk only replaces itself on Windows for now. Elsewhere it reports new versions.
int32_t bm_swap_files(const uint8_t *, size_t, const uint8_t *, size_t) { return bm::fail("This version cannot update itself"); }
void bm_clean_old(const uint8_t *, size_t) {}
int32_t bm_driver_limit(void) { return 0; }

// Browser overlays need a hidden browser whose picture can be read back, which is only written for Windows.
int32_t bm_browser_open(int32_t, const uint8_t *, size_t, int32_t, int32_t, int32_t, int32_t) {
    bm::post_event('B', "Browser overlays only work on Windows so far.");
    return bm::fail("Browser overlays only work on Windows so far.");
}
void bm_browser_close(int32_t) {}
int32_t bm_browser_texture(int32_t) { return 0; }
}
