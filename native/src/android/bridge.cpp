// Calls MainActivity.java for text, pictures, sound, the control panel and HTTPS.
#include "../internal.h"
#include "../unix/audio_unix.h"
#include "java.h"
#include <SDL3/SDL.h>
#include <SDL3/SDL_main.h>
#include <dlfcn.h>
#include <jni.h>
#include <vector>

namespace {
// One call of a static method. SDL attaches the thread to Java when it has to.
struct Java {
    JNIEnv *e = (JNIEnv *)SDL_GetAndroidJNIEnv();
    jclass c = nullptr;
    Java() {
        e->PushLocalFrame(16);
        jobject a = (jobject)SDL_GetAndroidActivity();
        if (a) c = e->GetObjectClass(a);
    }
    ~Java() { e->PopLocalFrame(nullptr); }
    jmethodID find(const char *name, const char *sig) { jmethodID m = c ? e->GetStaticMethodID(c, name, sig) : nullptr; clear(); return m; }
    bool clear() { if (!e->ExceptionCheck()) return true; e->ExceptionDescribe(); e->ExceptionClear(); return false; }
    // As bytes, because JNI's own text calls use a different kind of UTF-8.
    jbyteArray bytes(const void *p, size_t n) { jbyteArray a = e->NewByteArray((jsize)n); if (a) e->SetByteArrayRegion(a, 0, (jsize)n, (const jbyte *)p); return a; }
    jbyteArray bytes(const std::string &s) { return bytes(s.data(), s.size()); }
    std::vector<uint8_t> take(jobject o) {
        std::vector<uint8_t> v;
        if (clear() && o) { v.resize((size_t)e->GetArrayLength((jbyteArray)o)); e->GetByteArrayRegion((jbyteArray)o, 0, (jsize)v.size(), (jbyte *)v.data()); }
        return v;
    }
    template <class... A> std::vector<uint8_t> get(const char *name, const char *sig, A... a) { jmethodID m = find(name, sig); return m ? take(e->CallStaticObjectMethod(c, m, a...)) : std::vector<uint8_t>(); }
    template <class... A> int number(const char *name, const char *sig, A... a) { jmethodID m = find(name, sig); const int v = m ? e->CallStaticIntMethod(c, m, a...) : -1; return clear() ? v : -1; }
    template <class... A> void run(const char *name, const char *sig, A... a) { if (jmethodID m = find(name, sig)) e->CallStaticVoidMethod(c, m, a...); clear(); }
};

int32_t word(const std::vector<uint8_t> &v, size_t at) { return v[at] | v[at + 1] << 8 | v[at + 2] << 16 | v[at + 3] << 24; }
// Pictures arrive as width, height and premultiplied RGBA.
int32_t upload(const std::vector<uint8_t> &v, int32_t *w, int32_t *h) {
    if (v.size() < 12) return bm::fail("could not draw the picture");
    *w = word(v, 0); *h = word(v, 4);
    if (*w < 1 || *h < 1 || v.size() < 8 + (size_t)*w * *h * 4) return bm::fail("could not draw the picture");
    int id = bm_tex_data(*w, *h, BM_FMT_RGBA8);
    if (id > 0 && bm::gpu_upload_rows(id, v.data() + 8, (size_t)*w * 4)) { bm_tex_free(id); return -1; }
    return id;
}
} // namespace

namespace bm {
int java_fetch(const std::string &url, std::string &body) {
    Java j;
    const std::vector<uint8_t> v = j.get("fetch", "([B)[B", j.bytes(url));
    if (v.size() < 4) return 0;
    body.assign(v.begin() + 4, v.end());
    return word(v, 0);
}
bool java_open(const std::string &url) { Java j; return j.number("open", "([B)I", j.bytes(url)) == 1; }
std::string java_library_dir() { Java j; const auto v = j.get("libraryDir", "()[B"); return std::string(v.begin(), v.end()); }
void panel_pump() {}

bool save_png(const Path &path, int w, int h, const uint8_t *bgra) {
    Java j;
    if (j.number("savePng", "([BII[B)I", j.bytes(path), (jint)w, (jint)h, j.bytes(bgra, (size_t)w * h * 4)) == 1) return true;
    fail("could not save the screenshot");
    return false;
}

std::vector<uint8_t> jpeg(int w, int h, const uint8_t *bgra) {
    Java j;
    return j.get("jpeg", "(II[B)[B", (jint)w, (jint)h, j.bytes(bgra, (size_t)w * h * 4));
}

bool audio_devices(std::vector<AudioDevice> &out) {
    out = {{BM_AUDIO_OUTPUT, "played", "What other apps play"}, {BM_AUDIO_INPUT, "microphone", "Microphone"}};
    return true;
}
bool audio_capture(int kind, const std::string &, const std::atomic<bool> &stop, const std::function<void()> &running, const Push &push) {
    int id;
    { Java j; id = j.number("soundOpen", "(I)I", (jint)kind); }
    if (id < 0) return false; // still waiting for permission, or refused
    running();
    constexpr int FRAMES = 480;
    float buf[FRAMES * 2];
    bool ok = true;
    while (!stop && ok) {
        Java j;
        const std::vector<uint8_t> v = j.get("soundRead", "(I)[B", (jint)id);
        ok = v.size() == sizeof buf;
        if (ok) { memcpy(buf, v.data(), sizeof buf); push(buf, FRAMES, 2, BM_AUDIO_RATE); }
    }
    Java j;
    j.run("soundClose", "(I)V", (jint)id);
    return ok;
}
} // namespace bm

extern "C" {
int32_t bm_text_texture(const uint8_t *text, size_t len, const uint8_t *font, size_t fn, float px, int32_t weight, int32_t italic, float spacing, int32_t *w, int32_t *h) {
    Java j;
    return upload(j.get("text", "([B[BFIIF)[B", j.bytes(text, len), j.bytes(font, fn), (jdouble)px, (jint)weight, (jint)italic, (jdouble)spacing), w, h);
}
int32_t bm_card_texture(const uint8_t *text, size_t len, float px, int32_t *w, int32_t *h) {
    Java j;
    return upload(j.get("card", "([BF)[B", j.bytes(text, len), (jdouble)px), w, h);
}
int32_t bm_image_texture(const uint8_t *path, size_t len, int32_t *w, int32_t *h) {
    Java j;
    return upload(j.get("image", "([B)[B", j.bytes(path, len)), w, h);
}
void bm_look_up(void) { bm::post_event('F', "0\ncasual\ncursive\nmonospace\nsans-serif\nsans-serif-black\nsans-serif-condensed\nsans-serif-light\nsans-serif-medium\nsans-serif-smallcaps\nserif\nserif-monospace"); }

void bm_panel_start(const char *, const char *) {}
void bm_panel_stop(void) {}
void bm_panel_show(int32_t on) { Java j; j.run("panelShow", "(I)V", (jint)on); }
void bm_panel_prepare(void) { Java j; j.run("panelPrepare", "()V"); }
void bm_panel_drawn(void) {}
void bm_panel_place(int32_t, int32_t, int32_t, int32_t, int32_t) {}
void bm_panel_window(int32_t action) { if (action == 0) { bm_panel_show(0); bm::post_event('P', "{\"cmd\":\"panel_closed\"}"); } }
void bm_panel_view(int32_t, int32_t) {}
void bm_panel_frame(int32_t, int32_t, int32_t back) { Java j; j.run("panelColour", "(I)V", (jint)(back | 0xff000000)); }
void bm_panel_send(const uint8_t *json, size_t len) { Java j; j.run("panelSend", "([B)V", j.bytes(json, len)); }

JNIEXPORT void JNICALL Java_uk_co_lukeharper_bloodmilk_MainActivity_panelSaid(JNIEnv *e, jclass, jbyteArray a) {
    std::string s((size_t)e->GetArrayLength(a), '\0');
    e->GetByteArrayRegion(a, 0, (jsize)s.size(), (jbyte *)&s[0]);
    bm::panel_said(s);
}
}

// SDL starts this on a thread of its own. The Blood part is a library beside this one.
extern "C" JNIEXPORT int SDL_main(int, char **) {
    void *app = dlopen("libbloodmilk.so", RTLD_NOW);
    auto start = app ? (int32_t(*)())dlsym(app, "bm_android_main") : nullptr;
    if (!start) { SDL_Log("Bloodmilk could not be loaded: %s", dlerror()); return 1; }
    const int code = start();
    if (code) {
        uint8_t why[512]; const int n = bm_last_error(why, sizeof why);
        const std::string text = bm::str(why, n > 0 ? (size_t)n : 0);
        SDL_Log("Bloodmilk stopped with %d: %s", code, text.c_str());
        SDL_ShowSimpleMessageBox(SDL_MESSAGEBOX_ERROR, "Bloodmilk could not start", text.c_str(), nullptr);
    }
    return code;
}
