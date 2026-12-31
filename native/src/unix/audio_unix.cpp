// Sound capture shared by macOS and Linux: slots, history and rate conversion.
#include "audio_unix.h"
#include <algorithm>
#include <chrono>
#include <cstring>
#include <mutex>
#include <thread>

using Clock = std::chrono::steady_clock;

namespace {
struct Slot {
    std::mutex control;             // serialises open and close
    std::thread worker;
    std::atomic<bool> stop{false};
    std::atomic<int> state{BM_AUDIO_CLOSED};
    std::mutex ring_lock;
    std::vector<float> ring = std::vector<float>(BM_AUDIO_RING * 2);
    size_t head = 0;                // next frame to write
    Clock::time_point last_packet;
    double at = 0; float before[2] = {}; // rate conversion

    ~Slot() { shut(); }
    void shut() {
        stop = true;
        if (worker.joinable()) worker.join();
        state = BM_AUDIO_CLOSED;
    }
    void put(float l, float r) { ring[head * 2] = l; ring[head * 2 + 1] = r; head = (head + 1) % BM_AUDIO_RING; }
    void push(const float *src, size_t frames, int channels, double rate) {
        if (!src || !frames || channels < 1 || rate < 1000) return;
        std::lock_guard<std::mutex> g(ring_lock);
        const int right = channels > 1 ? 1 : 0;
        const double step = rate / BM_AUDIO_RATE;
        // `at` counts from the last frame of the packet before. Straight lines between frames are plenty for a picture.
        for (; at < (double)frames; at += step) {
            const size_t i = (size_t)at; const float k = (float)(at - (double)i);
            const float *b = src + i * channels, *a = i ? b - channels : nullptr;
            put((a ? a[0] : before[0]) * (1 - k) + b[0] * k, (a ? a[right] : before[1]) * (1 - k) + b[right] * k);
        }
        at -= (double)frames;
        before[0] = src[(frames - 1) * channels]; before[1] = src[(frames - 1) * channels + right];
        last_packet = Clock::now();
    }
    void clear() {
        std::lock_guard<std::mutex> g(ring_lock);
        std::fill(ring.begin(), ring.end(), 0.f);
        at = 0; before[0] = before[1] = 0;
    }
    void run(int kind, std::string id) {
        while (!stop) {
            const bool ok = bm::audio_capture(kind, id, stop, [this] { state = BM_AUDIO_RUNNING; },
                                              [this](const float *d, size_t n, int c, double r) { push(d, n, c, r); });
            clear();
            if (stop) break;
            state = BM_AUDIO_RETRYING;
            for (int i = 0; !ok && i < 50 && !stop; i++) std::this_thread::sleep_for(std::chrono::milliseconds(10));
        }
    }
};
std::mutex g_devices_lock;
std::vector<bm::AudioDevice> g_devices;
Slot g_slots[BM_AUDIO_SLOTS];
bool valid(int32_t s) { return s >= 0 && s < BM_AUDIO_SLOTS; }
int32_t copy_out(const std::string &s, uint8_t *out, size_t cap) {
    if (!out || s.size() + 1 > cap) return -1;
    memcpy(out, s.c_str(), s.size() + 1);
    return (int32_t)s.size();
}
} // namespace

extern "C" {
int32_t bm_audio_refresh(void) {
    std::vector<bm::AudioDevice> found;
    if (!bm::audio_devices(found)) return -1;
    std::lock_guard<std::mutex> g(g_devices_lock);
    g_devices = std::move(found);
    return (int32_t)g_devices.size();
}
int32_t bm_audio_device_kind(int32_t i) {
    std::lock_guard<std::mutex> g(g_devices_lock);
    return i >= 0 && (size_t)i < g_devices.size() ? g_devices[i].kind : -1;
}
int32_t bm_audio_device_id(int32_t i, uint8_t *out, size_t cap) {
    std::lock_guard<std::mutex> g(g_devices_lock);
    return i >= 0 && (size_t)i < g_devices.size() ? copy_out(g_devices[i].id, out, cap) : -1;
}
int32_t bm_audio_device_name(int32_t i, uint8_t *out, size_t cap) {
    std::lock_guard<std::mutex> g(g_devices_lock);
    return i >= 0 && (size_t)i < g_devices.size() ? copy_out(g_devices[i].name, out, cap) : -1;
}
int32_t bm_audio_open(int32_t slot, int32_t kind, const uint8_t *id, size_t len) {
    if (!valid(slot) || (kind != BM_AUDIO_OUTPUT && kind != BM_AUDIO_INPUT)) return -1;
    Slot &s = g_slots[slot];
    std::lock_guard<std::mutex> g(s.control);
    s.shut();
    s.clear();
    s.stop = false;
    s.state = BM_AUDIO_STARTING;
    s.worker = std::thread(&Slot::run, &s, kind, id && len ? std::string((const char *)id, len) : std::string());
    return 0;
}
void bm_audio_close(int32_t slot) {
    if (!valid(slot)) return;
    std::lock_guard<std::mutex> g(g_slots[slot].control);
    g_slots[slot].shut();
}
int32_t bm_audio_state(int32_t slot) { return valid(slot) ? g_slots[slot].state.load() : BM_AUDIO_CLOSED; }
int32_t bm_audio_latest(int32_t slot, float *out, size_t cap) {
    if (!valid(slot) || !out) return 0;
    Slot &s = g_slots[slot];
    const size_t frames = std::min<size_t>(cap / 2, BM_AUDIO_RING);
    std::lock_guard<std::mutex> g(s.ring_lock);
    // A device that stops sending would freeze the last sound on screen, so a stale ring reads as silence.
    if (Clock::now() - s.last_packet > std::chrono::milliseconds(120)) {
        memset(out, 0, frames * 2 * sizeof(float));
        return (int32_t)frames;
    }
    size_t at = (s.head + BM_AUDIO_RING - frames) % BM_AUDIO_RING;
    for (size_t i = 0; i < frames; i++, at = (at + 1) % BM_AUDIO_RING) { out[i * 2] = s.ring[at * 2]; out[i * 2 + 1] = s.ring[at * 2 + 1]; }
    return (int32_t)frames;
}
}
