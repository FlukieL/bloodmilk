// Lists devices, then measures the default output through loopback for two
// seconds. --tone plays a very quiet 440 Hz tone. It never opens a microphone.
#define NOMINMAX
#include <windows.h>
#include <mmsystem.h>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <vector>
#include "bm_audio.h"

int main(int argc, char **argv) {
    SetConsoleOutputCP(CP_UTF8);
    const bool tone = argc > 1 && !strcmp(argv[1], "--tone");
    int n = bm_audio_refresh();
    printf("devices: %d\n", n);
    for (int i = 0; i < n; i++) {
        uint8_t name[512];
        if (bm_audio_device_name(i, name, sizeof name) >= 0)
            printf("  %s  %s\n", bm_audio_device_kind(i) ? "input " : "output", (char *)name);
    }
    if (bm_audio_open(0, BM_AUDIO_OUTPUT, nullptr, 0)) return 1;
    std::vector<short> pcm(48000 * 2);
    HWAVEOUT wave = nullptr;
    WAVEHDR hdr{};
    if (tone) {
        for (size_t i = 0; i < pcm.size(); i++) pcm[i] = (short)(330 * sin(i * 6.283185307 * 440 / 48000));
        WAVEFORMATEX f{WAVE_FORMAT_PCM, 1, 48000, 96000, 2, 16, 0};
        if (waveOutOpen(&wave, WAVE_MAPPER, &f, 0, 0, CALLBACK_NULL)) { puts("no playback"); return 1; }
        hdr.lpData = (LPSTR)pcm.data();
        hdr.dwBufferLength = (DWORD)(pcm.size() * 2);
        waveOutPrepareHeader(wave, &hdr, sizeof hdr);
        waveOutWrite(wave, &hdr, sizeof hdr);
    }
    float peak = 0, last = 0;
    int crossings = 0;
    std::vector<float> buf(8192 * 2);
    for (int t = 0; t < 20; t++) {
        Sleep(90);
        int got = bm_audio_latest(0, buf.data(), buf.size());
        last = 0;
        int c = 0;
        for (int i = 1; i < got; i++) {
            last = std::max(last, std::fabs(buf[i * 2]));
            if (buf[i * 2 - 2] < 0 && buf[i * 2] >= 0) c++;
        }
        if (last >= peak) { peak = last; crossings = c; }
    }
    printf("state %d, peak %.5f, about %.0f Hz\n", bm_audio_state(0), peak, crossings * 48000.0 / 8192);
    if (wave) { waveOutReset(wave); waveOutUnprepareHeader(wave, &hdr, sizeof hdr); waveOutClose(wave); }
    Sleep(400);
    bm_audio_latest(0, buf.data(), buf.size());
    bm_audio_close(0);
    printf("closed, state %d\n", bm_audio_state(0));
    return 0;
}
