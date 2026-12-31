// macOS sound through Core Audio. What the Mac plays comes from a process tap
// (macOS 14.2 and later), which asks the user for permission the first time.
#include "audio_unix.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreAudio/AudioHardwareTapping.h>
#import <CoreAudio/CATapDescription.h>
#import <CoreAudio/CoreAudio.h>
#import <Foundation/Foundation.h>
#include <chrono>
#include <thread>

namespace {
constexpr AudioObjectPropertyAddress at(AudioObjectPropertySelector s, AudioObjectPropertyScope scope = kAudioObjectPropertyScopeGlobal) { return {s, scope, kAudioObjectPropertyElementMain}; }
template <class T> bool get(AudioObjectID o, AudioObjectPropertyAddress a, T &v) {
    UInt32 n = sizeof v;
    return AudioObjectGetPropertyData(o, &a, 0, nullptr, &n, &v) == noErr;
}
std::string text(AudioObjectID o, AudioObjectPropertySelector s) {
    CFStringRef v = nullptr;
    if (!get(o, at(s), v) || !v) return "";
    return ((NSString *)CFBridgingRelease(v)).UTF8String ?: "";
}
std::vector<AudioObjectID> devices() {
    AudioObjectPropertyAddress a = at(kAudioHardwarePropertyDevices);
    UInt32 n = 0;
    if (AudioObjectGetPropertyDataSize(kAudioObjectSystemObject, &a, 0, nullptr, &n) != noErr) return {};
    std::vector<AudioObjectID> all(n / sizeof(AudioObjectID));
    if (all.empty() || AudioObjectGetPropertyData(kAudioObjectSystemObject, &a, 0, nullptr, &n, all.data()) != noErr) return {};
    return all;
}
bool has_input(AudioObjectID d) {
    AudioObjectPropertyAddress a = at(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput);
    UInt32 n = 0;
    return AudioObjectGetPropertyDataSize(d, &a, 0, nullptr, &n) == noErr && n > 0;
}
AudioObjectID standard(int kind) {
    AudioObjectID d = kAudioObjectUnknown;
    get(kAudioObjectSystemObject, at(kind == BM_AUDIO_OUTPUT ? kAudioHardwarePropertyDefaultOutputDevice : kAudioHardwarePropertyDefaultInputDevice), d);
    return d;
}

// Everything the Mac plays, as an input device of our own.
struct Tap {
    AudioObjectID tap = kAudioObjectUnknown, device = kAudioObjectUnknown;
    bool open() {
        CATapDescription *d = [[CATapDescription alloc] initStereoGlobalTapButExcludeProcesses:@[]];
        d.name = @"Bloodmilk";
        d.privateTap = YES;
        d.muteBehavior = CATapUnmuted;
        if (AudioHardwareCreateProcessTap(d, &tap) != noErr) return false;
        const std::string output = text(standard(BM_AUDIO_OUTPUT), kAudioDevicePropertyDeviceUID);
        NSDictionary *make = @{
            @kAudioAggregateDeviceNameKey : @"Bloodmilk",
            @kAudioAggregateDeviceUIDKey : [@"bloodmilk-" stringByAppendingString:NSUUID.UUID.UUIDString],
            @kAudioAggregateDeviceMainSubDeviceKey : @(output.c_str()),
            @kAudioAggregateDeviceIsPrivateKey : @YES,
            @kAudioAggregateDeviceTapAutoStartKey : @YES,
            @kAudioAggregateDeviceSubDeviceListKey : @[ @{@kAudioSubDeviceUIDKey : @(output.c_str())} ],
            @kAudioAggregateDeviceTapListKey : @[ @{@kAudioSubTapUIDKey : d.UUID.UUIDString, @kAudioSubTapDriftCompensationKey : @YES} ],
        };
        return AudioHardwareCreateAggregateDevice((__bridge CFDictionaryRef)make, &device) == noErr;
    }
    ~Tap() {
        if (device != kAudioObjectUnknown) AudioHardwareDestroyAggregateDevice(device);
        if (tap != kAudioObjectUnknown) AudioHardwareDestroyProcessTap(tap);
    }
};
} // namespace

bool bm::audio_devices(std::vector<AudioDevice> &out) {
    // A tap hears every app, whichever speaker is in use, so there is one output to choose.
    out.push_back({BM_AUDIO_OUTPUT, "everything", "Everything this Mac plays"});
    for (AudioObjectID d : devices()) if (has_input(d)) out.push_back({BM_AUDIO_INPUT, text(d, kAudioDevicePropertyDeviceUID), text(d, kAudioObjectPropertyName)});
    return true;
}

bool bm::audio_capture(int kind, const std::string &id, const std::atomic<bool> &stop, const std::function<void()> &running, const Push &push) {
    @autoreleasepool {
        Tap tap;
        const AudioObjectID followed = standard(kind);
        AudioObjectID dev = followed;
        AudioStreamBasicDescription f{};
        if (kind == BM_AUDIO_OUTPUT) {
            if (!tap.open()) return false;
            dev = tap.device;
            if (!get(tap.tap, at(kAudioTapPropertyFormat), f)) return false;
        } else {
            if (!id.empty()) { dev = kAudioObjectUnknown; for (AudioObjectID d : devices()) if (text(d, kAudioDevicePropertyDeviceUID) == id) dev = d; }
            if (dev == kAudioObjectUnknown || !get(dev, at(kAudioDevicePropertyStreamFormat, kAudioObjectPropertyScopeInput), f)) return false;
            // Without this question macOS sends silence.
            if ([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] == AVAuthorizationStatusNotDetermined)
                [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio completionHandler:^(BOOL) {}];
        }
        double rate = f.mSampleRate;
        get(dev, at(kAudioDevicePropertyNominalSampleRate), rate);
        const Push *to = &push;
        AudioDeviceIOProcID proc = nullptr;
        // Runs on Core Audio's own thread. AudioDeviceDestroyIOProcID below waits for it.
        const OSStatus made = AudioDeviceCreateIOProcIDWithBlock(&proc, dev, nullptr, ^(const AudioTimeStamp *, const AudioBufferList *in, const AudioTimeStamp *, AudioBufferList *, const AudioTimeStamp *) {
            if (!in || !in->mNumberBuffers) return;
            // A tap's sound comes after the inputs that its output device may have.
            const AudioBuffer &b = in->mBuffers[kind == BM_AUDIO_OUTPUT ? in->mNumberBuffers - 1 : 0];
            if (b.mData && b.mNumberChannels) (*to)((const float *)b.mData, b.mDataByteSize / sizeof(float) / b.mNumberChannels, (int)b.mNumberChannels, rate);
        });
        if (made != noErr || !proc) return false;
        bool ok = AudioDeviceStart(dev, proc) == noErr;
        if (ok) running();
        auto checked = std::chrono::steady_clock::now();
        while (ok && !stop) {
            std::this_thread::sleep_for(std::chrono::milliseconds(20));
            if (std::chrono::steady_clock::now() - checked < std::chrono::seconds(1)) continue;
            checked = std::chrono::steady_clock::now();
            double now = rate;
            if ((id.empty() || kind == BM_AUDIO_OUTPUT) && standard(kind) != followed) break;
            if (!get(dev, at(kAudioDevicePropertyNominalSampleRate), now)) ok = false; // unplugged
            else if (now != rate) break;
        }
        AudioDeviceStop(dev, proc);
        AudioDeviceDestroyIOProcID(dev, proc);
        return ok;
    }
}
