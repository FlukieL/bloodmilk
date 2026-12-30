#define NOMINMAX
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <initguid.h>
#include <mmdeviceapi.h>
#include <audioclient.h>
#include <functiondiscoverykeys_devpkey.h>
#include <wrl/client.h>
#include <atomic>
#include <algorithm>
#include <chrono>
#include <cstring>
#include <mutex>
#include <string>
#include <thread>
#include <vector>
#include "bm_audio.h"

using Microsoft::WRL::ComPtr;
using Clock = std::chrono::steady_clock;

namespace {

struct ComScope {
    HRESULT hr = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    ~ComScope() { if (SUCCEEDED(hr)) CoUninitialize(); }
};

std::string narrow(const wchar_t *w) {
    int n = WideCharToMultiByte(CP_UTF8, 0, w, -1, nullptr, 0, nullptr, nullptr);
    if (n <= 1) return {};
    std::string s(n, '\0');
    WideCharToMultiByte(CP_UTF8, 0, w, -1, &s[0], n, nullptr, nullptr);
    s.pop_back();
    return s;
}

std::wstring widen(const std::string &s) {
    if (s.empty()) return {};
    int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0);
    std::wstring w(n, L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), &w[0], n);
    return w;
}

std::wstring device_id(IMMDevice *d) {
    LPWSTR p = nullptr;
    if (FAILED(d->GetId(&p))) return {};
    std::wstring s(p);
    CoTaskMemFree(p);
    return s;
}

HRESULT make_enumerator(ComPtr<IMMDeviceEnumerator> &e) {
    return CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL, IID_PPV_ARGS(&e));
}

struct Slot {
    std::mutex control;             // serialises open and close
    std::thread worker;
    std::atomic<bool> stop{false};
    std::atomic<int> state{BM_AUDIO_CLOSED};
    std::mutex ring_lock;
    std::vector<float> ring = std::vector<float>(BM_AUDIO_RING * 2);
    size_t head = 0;                // next frame to write
    Clock::time_point last_packet;

    ~Slot() { shut(); }

    void shut() {
        stop = true;
        if (worker.joinable()) worker.join();
        state = BM_AUDIO_CLOSED;
    }

    void push(const float *src, size_t frames) {
        std::lock_guard<std::mutex> g(ring_lock);
        for (size_t i = 0; i < frames; i++) {
            ring[head * 2] = src ? src[i * 2] : 0.f;
            ring[head * 2 + 1] = src ? src[i * 2 + 1] : 0.f;
            head = (head + 1) % BM_AUDIO_RING;
        }
        last_packet = Clock::now();
    }

    void clear() {
        std::lock_guard<std::mutex> g(ring_lock);
        std::fill(ring.begin(), ring.end(), 0.f);
    }

    // Runs until stopped, the device fails, or the followed default changes.
    HRESULT capture(int kind, const std::wstring &want) {
        ComPtr<IMMDeviceEnumerator> en;
        HRESULT hr = make_enumerator(en);
        if (FAILED(hr)) return hr;
        const EDataFlow flow = kind == BM_AUDIO_OUTPUT ? eRender : eCapture;
        ComPtr<IMMDevice> dev;
        hr = want.empty() ? en->GetDefaultAudioEndpoint(flow, eConsole, &dev)
                          : en->GetDevice(want.c_str(), &dev);
        if (FAILED(hr)) return hr;
        const std::wstring current = device_id(dev.Get());

        ComPtr<IAudioClient> client;
        hr = dev->Activate(__uuidof(IAudioClient), CLSCTX_ALL, nullptr, (void **)client.GetAddressOf());
        if (FAILED(hr)) return hr;
        WAVEFORMATEX f{};
        f.wFormatTag = WAVE_FORMAT_IEEE_FLOAT;
        f.nChannels = 2;
        f.nSamplesPerSec = BM_AUDIO_RATE;
        f.wBitsPerSample = 32;
        f.nBlockAlign = 8;
        f.nAvgBytesPerSec = BM_AUDIO_RATE * 8;
        DWORD flags = AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM | AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY;
        if (kind == BM_AUDIO_OUTPUT) flags |= AUDCLNT_STREAMFLAGS_LOOPBACK;
        hr = client->Initialize(AUDCLNT_SHAREMODE_SHARED, flags, 1000000 /* 100 ms */, 0, &f, nullptr);
        if (FAILED(hr)) return hr;
        ComPtr<IAudioCaptureClient> cap;
        hr = client->GetService(IID_PPV_ARGS(&cap));
        if (FAILED(hr)) return hr;
        hr = client->Start();
        if (FAILED(hr)) return hr;
        state = BM_AUDIO_RUNNING;

        auto checked = Clock::now();
        while (!stop) {
            UINT32 packet = 0;
            while (SUCCEEDED(hr = cap->GetNextPacketSize(&packet)) && packet) {
                BYTE *data = nullptr;
                UINT32 frames = 0;
                DWORD bits = 0;
                hr = cap->GetBuffer(&data, &frames, &bits, nullptr, nullptr);
                if (FAILED(hr)) break;
                push(bits & AUDCLNT_BUFFERFLAGS_SILENT ? nullptr : (const float *)data, frames);
                hr = cap->ReleaseBuffer(frames);
                if (FAILED(hr)) break;
            }
            if (FAILED(hr)) break;
            if (want.empty() && Clock::now() - checked > std::chrono::seconds(1)) {
                checked = Clock::now();
                ComPtr<IMMDevice> now;
                if (SUCCEEDED(en->GetDefaultAudioEndpoint(flow, eConsole, &now)) &&
                    device_id(now.Get()) != current) break;
            }
            Sleep(4);
        }
        client->Stop();
        return hr;
    }

    void run(int kind, std::wstring want) {
        ComScope com;
        while (!stop) {
            HRESULT hr = capture(kind, want);
            clear();
            if (stop) break;
            state = BM_AUDIO_RETRYING;
            // Failure means the device is missing or busy, so wait before retrying.
            for (int i = 0; FAILED(hr) && i < 50 && !stop; i++) Sleep(10);
        }
    }
};

struct Device { int kind; std::string id, name; };
std::mutex g_devices_lock;
std::vector<Device> g_devices;
Slot g_slots[BM_AUDIO_SLOTS];

bool valid(int32_t slot) { return slot >= 0 && slot < BM_AUDIO_SLOTS; }

int32_t copy_out(const std::string &s, uint8_t *out, size_t cap) {
    if (!out || s.size() + 1 > cap) return -1;
    memcpy(out, s.c_str(), s.size() + 1);
    return (int32_t)s.size();
}

} // namespace

extern "C" {

int32_t bm_audio_refresh(void) {
    ComScope com;
    ComPtr<IMMDeviceEnumerator> en;
    if (FAILED(make_enumerator(en))) return -1;
    std::vector<Device> found;
    for (int kind = 0; kind < 2; kind++) {
        ComPtr<IMMDeviceCollection> all;
        UINT count = 0;
        if (FAILED(en->EnumAudioEndpoints(kind == BM_AUDIO_OUTPUT ? eRender : eCapture,
                                          DEVICE_STATE_ACTIVE, &all)) ||
            FAILED(all->GetCount(&count))) return -1;
        for (UINT i = 0; i < count; i++) {
            ComPtr<IMMDevice> dev;
            ComPtr<IPropertyStore> props;
            if (FAILED(all->Item(i, &dev)) || FAILED(dev->OpenPropertyStore(STGM_READ, &props))) continue;
            PROPVARIANT v;
            PropVariantInit(&v);
            std::string name = "Unnamed device";
            if (SUCCEEDED(props->GetValue(PKEY_Device_FriendlyName, &v)) && v.vt == VT_LPWSTR)
                name = narrow(v.pwszVal);
            PropVariantClear(&v);
            found.push_back({kind, narrow(device_id(dev.Get()).c_str()), name});
        }
    }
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
    std::string want = id && len ? std::string((const char *)id, len) : std::string();
    s.worker = std::thread(&Slot::run, &s, kind, widen(want));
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
    // Loopback sends no packets while nothing plays, which would freeze the last
    // sound on screen, so a stale ring reads as silence.
    if (Clock::now() - s.last_packet > std::chrono::milliseconds(120)) {
        memset(out, 0, frames * 2 * sizeof(float));
        return (int32_t)frames;
    }
    size_t at = (s.head + BM_AUDIO_RING - frames) % BM_AUDIO_RING;
    for (size_t i = 0; i < frames; i++, at = (at + 1) % BM_AUDIO_RING) {
        out[i * 2] = s.ring[at * 2];
        out[i * 2 + 1] = s.ring[at * 2 + 1];
    }
    return (int32_t)frames;
}

} // extern "C"
