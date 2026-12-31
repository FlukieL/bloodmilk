// What a sound system has to provide. audio_unix.cpp does the rest.
#pragma once
#include <atomic>
#include <functional>
#include <string>
#include <vector>
#include "bm_audio.h"

namespace bm {
struct AudioDevice { int kind; std::string id, name; };
// Interleaved float frames at any rate. More than two channels use the first two.
using Push = std::function<void(const float *data, size_t frames, int channels, double rate)>;
bool audio_devices(std::vector<AudioDevice> &out);
// Runs until stopped, or returns when the device fails or the followed default
// changes. Calls running once sound can arrive. Returns false after a failure.
bool audio_capture(int kind, const std::string &id, const std::atomic<bool> &stop, const std::function<void()> &running, const Push &push);
} // namespace bm
