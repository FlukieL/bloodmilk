// Clock, paths, child processes, HTTPS and file replacement for updates.
#include "internal.h"
#include <bcrypt.h>
#include <shellapi.h>
#include <shlobj.h>
#include <winhttp.h>
#include <filesystem>
#include <thread>
#include <vector>

namespace fs = std::filesystem;

namespace {
struct Handle { HINTERNET h; ~Handle() { if (h) WinHttpCloseHandle(h); } operator HINTERNET() const { return h; } };

struct Sha256 {
    BCRYPT_ALG_HANDLE alg = nullptr; BCRYPT_HASH_HANDLE hash = nullptr;
    Sha256() { BCryptOpenAlgorithmProvider(&alg, BCRYPT_SHA256_ALGORITHM, nullptr, 0); BCryptCreateHash(alg, &hash, nullptr, 0, nullptr, 0, 0); }
    ~Sha256() { BCryptDestroyHash(hash); BCryptCloseAlgorithmProvider(alg, 0); }
    void add(const void *p, size_t n) { BCryptHashData(hash, (PUCHAR)p, (ULONG)n, 0); }
    std::string hex() {
        uint8_t d[32]; BCryptFinishHash(hash, d, 32, 0);
        std::string s;
        for (auto b : d) { char t[3]; sprintf_s(t, "%02x", b); s += t; }
        return s;
    }
};

// Returns the HTTP status, or 0 when the transfer failed.
int fetch(const std::wstring &url, const std::wstring &path, std::string &body, std::string &sha) {
    URL_COMPONENTS u{sizeof u};
    wchar_t host[256], obj[4096];
    u.lpszHostName = host; u.dwHostNameLength = 256; u.lpszUrlPath = obj; u.dwUrlPathLength = 4096;
    if (!WinHttpCrackUrl(url.c_str(), 0, 0, &u) || u.nScheme != INTERNET_SCHEME_HTTPS) return 0;
    Handle s{WinHttpOpen(L"Bloodmilk", WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY, nullptr, nullptr, 0)};
    WinHttpSetTimeouts(s, 10000, 10000, 15000, 30000);
    Handle c{WinHttpConnect(s, host, u.nPort, 0)};
    Handle r{WinHttpOpenRequest(c, L"GET", obj, nullptr, nullptr, nullptr, WINHTTP_FLAG_SECURE)}; // redirects never drop to http
    if (!r || !WinHttpSendRequest(r, L"Accept: */*\r\n", (DWORD)-1, nullptr, 0, 0, 0) || !WinHttpReceiveResponse(r, nullptr)) return 0;
    DWORD status = 0, n = sizeof status;
    WinHttpQueryHeaders(r, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, nullptr, &status, &n, nullptr);
    HANDLE f = INVALID_HANDLE_VALUE;
    if (!path.empty() && status == 200) {
        f = CreateFileW(path.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, 0, nullptr);
        if (f == INVALID_HANDLE_VALUE) return 0;
    }
    Sha256 h;
    std::vector<char> buf(65536);
    bool ok = true;
    for (;;) {
        DWORD got = 0, put = 0;
        if (!WinHttpReadData(r, buf.data(), (DWORD)buf.size(), &got)) { ok = false; break; }
        if (!got) break;
        h.add(buf.data(), got);
        if (f != INVALID_HANDLE_VALUE) { if (!WriteFile(f, buf.data(), got, &put, nullptr) || put != got) { ok = false; break; } }
        else if (body.size() + got <= 900000) body.append(buf.data(), got);
        else { ok = false; break; }
    }
    if (f != INVALID_HANDLE_VALUE) CloseHandle(f);
    sha = h.hex();
    return ok ? (int)status : 0;
}
} // namespace

extern "C" {
void bm_local_time(int32_t *o, size_t cap) {
    SYSTEMTIME t;
    GetLocalTime(&t);
    const int32_t v[8] = {t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute, t.wSecond, t.wMilliseconds, t.wDayOfWeek};
    for (size_t i = 0; i < cap && i < 8; i++) o[i] = v[i];
}
int32_t bm_exe_dir(uint8_t *out, size_t cap) {
    wchar_t p[4096];
    DWORD n = GetModuleFileNameW(nullptr, p, 4096);
    std::wstring s(p, n);
    return bm::give(bm::utf8(s.substr(0, s.find_last_of(L'\\'))), out, cap);
}
int32_t bm_appdata_dir(uint8_t *out, size_t cap) {
    PWSTR p = nullptr;
    if (FAILED(SHGetKnownFolderPath(FOLDERID_RoamingAppData, 0, nullptr, &p))) return -1;
    std::string s = bm::utf8(p);
    CoTaskMemFree(p);
    return bm::give(s, out, cap);
}
int32_t bm_run(const uint8_t *cmd, size_t len, uint8_t *out, size_t cap, int32_t *out_len) {
    SECURITY_ATTRIBUTES sa{sizeof sa, nullptr, TRUE};
    HANDLE rd, wr;
    if (!CreatePipe(&rd, &wr, &sa, 0)) return bm::fail("could not start a helper program");
    SetHandleInformation(rd, HANDLE_FLAG_INHERIT, 0);
    STARTUPINFOW si{sizeof si};
    si.dwFlags = STARTF_USESTDHANDLES; si.hStdOutput = si.hStdError = wr;
    PROCESS_INFORMATION pi{};
    std::wstring c = bm::wide(bm::str(cmd, len));
    BOOL ok = CreateProcessW(nullptr, &c[0], nullptr, nullptr, TRUE, CREATE_NO_WINDOW, nullptr, nullptr, &si, &pi);
    CloseHandle(wr);
    if (!ok) { CloseHandle(rd); return bm::fail("could not start a helper program"); }
    size_t used = 0;
    char b[4096];
    DWORD n;
    while (ReadFile(rd, b, sizeof b, &n, nullptr) && n) { size_t k = std::min<size_t>(n, cap - used); memcpy(out + used, b, k); used += k; }
    WaitForSingleObject(pi.hProcess, 60000);
    DWORD code = 1;
    GetExitCodeProcess(pi.hProcess, &code);
    CloseHandle(rd); CloseHandle(pi.hThread); CloseHandle(pi.hProcess);
    *out_len = (int32_t)used;
    return (int32_t)(code & 0x7fffffff);
}
int32_t bm_launch(const uint8_t *cmd, size_t len) {
    STARTUPINFOW si{sizeof si};
    PROCESS_INFORMATION pi{};
    std::wstring c = bm::wide(bm::str(cmd, len));
    if (!CreateProcessW(nullptr, &c[0], nullptr, nullptr, FALSE, 0, nullptr, nullptr, &si, &pi)) return bm::fail("could not start the program");
    CloseHandle(pi.hThread); CloseHandle(pi.hProcess);
    return 0;
}
int32_t bm_open_folder(const uint8_t *path, size_t len) {
    std::wstring p = bm::wide(bm::str(path, len));
    if (!(GetFileAttributesW(p.c_str()) & FILE_ATTRIBUTE_DIRECTORY)) return bm::fail("not a folder");
    ShellExecuteW(nullptr, L"explore", p.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
    return 0;
}
int32_t bm_open_web(const uint8_t *url, size_t len) {
    const std::wstring u = bm::wide(bm::str(url, len));
    if (u.rfind(L"https://", 0)) return bm::fail("not a web address");
    ShellExecuteW(nullptr, L"open", u.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
    return 0;
}
int32_t bm_fetch(int32_t id, const uint8_t *url, size_t un, const uint8_t *path, size_t pn) {
    std::wstring u = bm::wide(bm::str(url, un)), p = bm::wide(bm::str(path, pn));
    std::thread([id, u, p] {
        std::string body, sha;
        int status = fetch(u, p, body, sha);
        bm::post_event('H', std::to_string(id) + "\n" + std::to_string(status) + "\n" + sha + "\n" + body);
    }).detach();
    return 0;
}
int32_t bm_swap_files(const uint8_t *src, size_t sn, const uint8_t *dst, size_t dn) {
    const fs::path from = bm::wide(bm::str(src, sn)), to = bm::wide(bm::str(dst, dn));
    std::vector<std::pair<fs::path, fs::path>> moved; // old name, parked name
    std::vector<fs::path> added;
    std::error_code ec;
    bool ok = fs::is_directory(from, ec);
    if (ok) for (auto it = fs::recursive_directory_iterator(from, ec); ok && !ec && it != fs::recursive_directory_iterator(); it.increment(ec)) {
        const fs::path target = to / fs::relative(it->path(), from, ec);
        if (it->is_directory()) { fs::create_directories(target, ec); ok = !ec; continue; }
        if (fs::exists(target, ec)) {
            fs::path park = target; park += L".bm-old";
            // A running program can be renamed but not overwritten.
            ok = MoveFileExW(target.c_str(), park.c_str(), MOVEFILE_REPLACE_EXISTING);
            if (ok) moved.push_back({target, park});
        }
        if (ok) { ok = CopyFileW(it->path().c_str(), target.c_str(), FALSE); added.push_back(target); }
    }
    if (ok && !ec) return 0;
    for (auto &a : added) DeleteFileW(a.c_str()); // put everything back
    for (auto &m : moved) MoveFileExW(m.second.c_str(), m.first.c_str(), MOVEFILE_REPLACE_EXISTING);
    return bm::fail("The update could not replace the program files");
}
void bm_clean_old(const uint8_t *dir, size_t len) {
    std::error_code ec;
    for (auto it = fs::recursive_directory_iterator(bm::wide(bm::str(dir, len)), fs::directory_options::skip_permission_denied, ec); !ec && it != fs::recursive_directory_iterator(); it.increment(ec))
        if (it->path().extension() == L".bm-old") DeleteFileW(it->path().c_str());
}
}
