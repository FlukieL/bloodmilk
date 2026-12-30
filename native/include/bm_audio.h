// Bloodmilk native layer: audio capture. Plain C ABI so Blood can import it.
// Capture only. Analysis (FFT, bands, beats) belongs to the Blood side.
#pragma once
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

#define BM_AUDIO_SLOTS 2        // 0 = main visuals, 1 = reactive layer
#define BM_AUDIO_RATE 48000     // every slot is converted to this rate
#define BM_AUDIO_RING 16384     // frames of history kept per slot

enum { BM_AUDIO_OUTPUT = 0, BM_AUDIO_INPUT = 1 }; // OUTPUT is captured by loopback

// slot state, returned by bm_audio_state
enum { BM_AUDIO_CLOSED = 0, BM_AUDIO_STARTING = 1, BM_AUDIO_RUNNING = 2, BM_AUDIO_RETRYING = 3 };

// Refreshes the device list and returns the number of active devices, or -1.
int32_t bm_audio_refresh(void);
int32_t bm_audio_device_kind(int32_t index);
// Both copy NUL-terminated UTF-8 and return its length, or -1 if it does not fit.
int32_t bm_audio_device_id(int32_t index, uint8_t *out, size_t cap);
int32_t bm_audio_device_name(int32_t index, uint8_t *out, size_t cap);

// id is UTF-8; an empty id follows the Windows default device as it changes.
int32_t bm_audio_open(int32_t slot, int32_t kind, const uint8_t *id, size_t id_len);
void bm_audio_close(int32_t slot);
int32_t bm_audio_state(int32_t slot);
// Copies the newest cap/2 frames, interleaved stereo, oldest first. Silence is
// zeros. Returns the frames written.
int32_t bm_audio_latest(int32_t slot, float *out, size_t cap);

#ifdef __cplusplus
}
#endif
