// Linux sound through the PulseAudio interface, which PipeWire also provides.
// Every output has a "monitor" that records what it plays.
#include "audio_unix.h"
#include <pulse/pulseaudio.h>
#include <pulse/simple.h>
#include <chrono>

namespace {
struct Asked { std::string sink, source; std::vector<bm::AudioDevice> found; };

// Asks the sound server once. Returns false when there is none.
bool ask(Asked &a, bool list) {
    pa_mainloop *loop = pa_mainloop_new();
    pa_context *c = pa_context_new(pa_mainloop_get_api(loop), "Bloodmilk");
    bool ok = false;
    if (pa_context_connect(c, nullptr, PA_CONTEXT_NOAUTOSPAWN, nullptr) >= 0) {
        for (;;) {
            const pa_context_state_t s = pa_context_get_state(c);
            if (s == PA_CONTEXT_READY) { ok = true; break; }
            if (!PA_CONTEXT_IS_GOOD(s) || pa_mainloop_iterate(loop, 1, nullptr) < 0) break;
        }
    }
    auto wait = [&](pa_operation *o) {
        if (!o) { ok = false; return; }
        while (pa_operation_get_state(o) == PA_OPERATION_RUNNING) if (pa_mainloop_iterate(loop, 1, nullptr) < 0) { ok = false; break; }
        pa_operation_unref(o);
    };
    if (ok) wait(pa_context_get_server_info(c, [](pa_context *, const pa_server_info *i, void *p) {
        if (!i) return;
        if (i->default_sink_name) ((Asked *)p)->sink = i->default_sink_name;
        if (i->default_source_name) ((Asked *)p)->source = i->default_source_name;
    }, &a));
    if (ok && list) {
        wait(pa_context_get_sink_info_list(c, [](pa_context *, const pa_sink_info *i, int end, void *p) {
            if (!end && i && i->monitor_source_name) ((Asked *)p)->found.push_back({BM_AUDIO_OUTPUT, i->monitor_source_name, i->description ? i->description : i->name});
        }, &a));
        wait(pa_context_get_source_info_list(c, [](pa_context *, const pa_source_info *i, int end, void *p) {
            if (!end && i && i->monitor_of_sink == PA_INVALID_INDEX) ((Asked *)p)->found.push_back({BM_AUDIO_INPUT, i->name, i->description ? i->description : i->name});
        }, &a));
    }
    pa_context_disconnect(c);
    pa_context_unref(c);
    pa_mainloop_free(loop);
    return ok;
}
} // namespace

bool bm::audio_devices(std::vector<AudioDevice> &out) {
    Asked a;
    if (!ask(a, true)) return false;
    out = std::move(a.found);
    return true;
}

bool bm::audio_capture(int kind, const std::string &id, const std::atomic<bool> &stop, const std::function<void()> &running, const Push &push) {
    std::string dev = id;
    auto standard = [kind] { Asked a; return !ask(a, false) ? std::string() : kind == BM_AUDIO_OUTPUT ? a.sink + ".monitor" : a.source; };
    if (id.empty() && (dev = standard()).empty()) return false;
    const pa_sample_spec spec{PA_SAMPLE_FLOAT32NE, BM_AUDIO_RATE, 2};
    constexpr size_t FRAMES = 256;
    pa_buffer_attr attr{(uint32_t)-1, (uint32_t)-1, (uint32_t)-1, (uint32_t)-1, FRAMES * 8};
    pa_simple *s = pa_simple_new(nullptr, "Bloodmilk", PA_STREAM_RECORD, dev.c_str(), "Music visualiser", &spec, nullptr, &attr, nullptr);
    if (!s) return false;
    running();
    float buf[FRAMES * 2];
    bool ok = true;
    auto checked = std::chrono::steady_clock::now();
    while (!stop && (ok = pa_simple_read(s, buf, sizeof buf, nullptr) >= 0)) {
        push(buf, FRAMES, 2, BM_AUDIO_RATE);
        if (id.empty() && std::chrono::steady_clock::now() - checked > std::chrono::seconds(2)) {
            checked = std::chrono::steady_clock::now();
            const std::string now = standard();
            if (!now.empty() && now != dev) break;
        }
    }
    pa_simple_free(s);
    return ok;
}
