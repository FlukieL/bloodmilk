// Browser overlays. Each page renders into a composition visual that never
// reaches the desktop. Windows.Graphics.Capture turns the visual into frames
// with their alpha intact, so transparent pages need no keying.
#include "internal.h"
#include <unknwn.h>
#include <wrl.h>
#include <d3d11.h>
#include <dxgi1_2.h>
#include <winrt/base.h>
// The 10.0.19041 SDK calls impl::wait_for before declaring it, which Clang
// rejects. Nothing here waits on an async action, so a declaration is enough.
namespace winrt::Windows::Foundation { enum class AsyncStatus : int32_t; struct IAsyncAction; }
namespace winrt::impl { Windows::Foundation::AsyncStatus wait_for(Windows::Foundation::IAsyncAction const &, Windows::Foundation::TimeSpan const &); }
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Numerics.h>
#include <winrt/Windows.UI.Composition.h>
#include <winrt/Windows.Graphics.Capture.h>
#include <winrt/Windows.Graphics.DirectX.h>
#include <winrt/Windows.Graphics.DirectX.Direct3D11.h>
#include <windows.graphics.directx.direct3d11.interop.h>
#include <WebView2.h>
#include <WebView2EnvironmentOptions.h>
#include <algorithm>
#include <atomic>
#include <chrono>
#include <memory>
#include <mutex>
#include <vector>
#include "webview.h"

using Microsoft::WRL::Callback;
using Microsoft::WRL::ComPtr;
namespace wuc = winrt::Windows::UI::Composition;
namespace wgc = winrt::Windows::Graphics::Capture;
namespace wgd = winrt::Windows::Graphics::DirectX;

// Newer than the SDK used here. Windows holds a capture just under 60 frames a second until told otherwise.
struct __declspec(uuid("67c0ea62-1f85-5061-925a-239be0ac09cb")) CaptureSession5 : ::IInspectable {
    virtual HRESULT __stdcall get_MinUpdateInterval(int64_t *hundred_ns) = 0;
    virtual HRESULT __stdcall put_MinUpdateInterval(int64_t hundred_ns) = 0;
};

namespace {
ComPtr<ICoreWebView2Environment> g_env;
bool g_env_failed, g_env_pending;
std::vector<std::function<void(ICoreWebView2Environment *)>> g_waiting;

using Clock = std::chrono::steady_clock;
struct Pixels { std::mutex lock; std::vector<uint8_t> data; int w = 0, h = 0; bool fresh = false; };

struct View { // host thread, except for frame()
    std::shared_ptr<Pixels> out;
    ComPtr<ICoreWebView2CompositionController> comp;
    ComPtr<ICoreWebView2Controller> ctl;
    wuc::ContainerVisual root{nullptr};
    wgc::Direct3D11CaptureFramePool pool{nullptr};
    wgc::GraphicsCaptureSession session{nullptr};
    winrt::event_token token{};
    ComPtr<ID3D11Texture2D> staging;
    std::mutex frame_lock;
    std::vector<uint8_t> back; // filled here, then swapped in, so drawing never waits for a copy
    Clock::time_point due{};
    int w = 0, h = 0, fps = 60;
    bool closed = false, waiting = false;

    void close() {
        { std::lock_guard<std::mutex> g(frame_lock); closed = true; }
        if (pool) { pool.FrameArrived(token); pool.Close(); pool = nullptr; }
        if (session) { session.Close(); session = nullptr; }
        if (ctl) ctl->Close();
        ctl.Reset(); comp.Reset(); root = nullptr;
    }
};

struct Slot { // shared between the threads, guarded by g_slot_lock
    std::string url; int w = 0, h = 0, fps = 60, muted = 1; bool wanted = false;
    std::shared_ptr<Pixels> pixels;
};
std::mutex g_slot_lock;
Slot g_slots[BM_BROWSERS];
std::shared_ptr<View> g_views[BM_BROWSERS];
struct Uploaded { int id = 0, w = 0, h = 0; } g_uploaded[BM_BROWSERS]; // render thread

ComPtr<ID3D11Device> g_d3d;
ComPtr<ID3D11DeviceContext> g_ctx;
std::mutex g_ctx_lock;
wgd::Direct3D11::IDirect3DDevice g_rt_device{nullptr};
wuc::Compositor g_compositor{nullptr};

bool graphics() {
    if (g_rt_device) return true;
    if (FAILED(D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr, D3D11_CREATE_DEVICE_BGRA_SUPPORT, nullptr, 0, D3D11_SDK_VERSION, &g_d3d, nullptr, &g_ctx))) return false;
    ComPtr<IDXGIDevice> dx;
    g_d3d.As(&dx);
    winrt::com_ptr<::IInspectable> insp;
    if (FAILED(CreateDirect3D11DeviceFromDXGIDevice(dx.Get(), insp.put()))) return false;
    g_rt_device = insp.as<wgd::Direct3D11::IDirect3DDevice>();
    g_compositor = wuc::Compositor();
    return true;
}

void read_frame(View *v); // with frame_lock held
void pause(Clock::duration time);

void on_frame(std::shared_ptr<View> v, wgc::Direct3D11CaptureFramePool const &pool) {
    auto frame = pool.TryGetNextFrame();
    if (!frame) return;
    std::lock_guard<std::mutex> g(v->frame_lock);
    if (v->closed) return;
    winrt::com_ptr<ID3D11Texture2D> tex;
    auto access = frame.Surface().as<::Windows::Graphics::DirectX::Direct3D11::IDirect3DDxgiInterfaceAccess>();
    if (FAILED(access->GetInterface(__uuidof(ID3D11Texture2D), tex.put_void()))) return;
    D3D11_TEXTURE2D_DESC d;
    tex->GetDesc(&d);
    {
        std::lock_guard<std::mutex> c(g_ctx_lock);
        if (!v->staging) {
            d.Usage = D3D11_USAGE_STAGING; d.BindFlags = 0; d.MiscFlags = 0; d.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
            if (FAILED(g_d3d->CreateTexture2D(&d, nullptr, &v->staging))) return;
        }
        g_ctx->CopyResource(v->staging.Get(), tex.get());
    }
    if (v->waiting) return; // the read that is due takes this frame instead
    // A frame that comes too soon is read late, never dropped. A page that
    // stands still sends no other, and would stay blank.
    const auto left = v->due - Clock::now();
    if (left <= std::chrono::milliseconds(2)) { read_frame(v.get()); return; }
    struct Due { std::weak_ptr<View> view; Clock::duration left; };
    auto due = std::make_unique<Due>(Due{v, left});
    v->waiting = TrySubmitThreadpoolCallback([](PTP_CALLBACK_INSTANCE inst, void *p) {
        std::unique_ptr<Due> due((Due *)p);
        CallbackMayRunLong(inst);
        pause(due->left);
        if (auto v = due->view.lock()) { std::lock_guard<std::mutex> g(v->frame_lock); v->waiting = false; if (!v->closed) read_frame(v.get()); }
    }, due.get(), nullptr);
    if (v->waiting) due.release(); else read_frame(v.get());
}

// Sleep alone is up to 15 ms late, which is a whole frame.
void pause(Clock::duration time) {
    LARGE_INTEGER t;
    t.QuadPart = -std::max<LONGLONG>(std::chrono::duration_cast<std::chrono::nanoseconds>(time).count() / 100, 1);
    HANDLE timer = CreateWaitableTimerExW(nullptr, nullptr, CREATE_WAITABLE_TIMER_HIGH_RESOLUTION, TIMER_ALL_ACCESS);
    if (timer && SetWaitableTimer(timer, &t, 0, nullptr, nullptr, FALSE)) WaitForSingleObject(timer, INFINITE);
    else Sleep((DWORD)std::chrono::duration_cast<std::chrono::milliseconds>(time).count());
    if (timer) CloseHandle(timer);
}

void read_frame(View *v) {
    // Counted from when it was due, so that being a little late does not add up.
    const auto now = Clock::now();
    const auto gap = std::chrono::duration_cast<Clock::duration>(std::chrono::duration<double>(1.0 / v->fps));
    v->due = std::max(v->due + gap, now);
    std::lock_guard<std::mutex> c(g_ctx_lock);
    D3D11_TEXTURE2D_DESC d;
    v->staging->GetDesc(&d);
    D3D11_MAPPED_SUBRESOURCE m;
    if (FAILED(g_ctx->Map(v->staging.Get(), 0, D3D11_MAP_READ, 0, &m))) return;
    v->back.resize((size_t)v->w * v->h * 4);
    for (int y = 0; y < v->h && y < (int)d.Height; y++)
        memcpy(&v->back[(size_t)y * v->w * 4], (uint8_t *)m.pData + (size_t)y * m.RowPitch, (size_t)std::min<int>(v->w, d.Width) * 4);
    g_ctx->Unmap(v->staging.Get(), 0);
    std::lock_guard<std::mutex> p(v->out->lock);
    v->out->w = v->w; v->out->h = v->h;
    v->out->data.swap(v->back);
    v->out->fresh = true;
}

void start_view(int i, const Slot &s, std::shared_ptr<View> v, ICoreWebView2Environment *env) {
    ComPtr<ICoreWebView2Environment3> env3;
    if (!env || FAILED(env->QueryInterface(IID_PPV_ARGS(&env3)))) { bm::post_event('B', "Browser overlays need the Microsoft Edge WebView2 runtime."); return; }
    env3->CreateCoreWebView2CompositionController(bm::host_hidden_window(), Callback<ICoreWebView2CreateCoreWebView2CompositionControllerCompletedHandler>(
        [i, s, v](HRESULT hr, ICoreWebView2CompositionController *c) -> HRESULT {
            if (g_views[i] != v) { ComPtr<ICoreWebView2Controller> stale; if (c && SUCCEEDED(c->QueryInterface(IID_PPV_ARGS(&stale)))) stale->Close(); return S_OK; }
            if (FAILED(hr) || !c) { bm::post_event('B', "A browser overlay could not start."); return S_OK; }
            try {
                v->comp = c;
                c->QueryInterface(IID_PPV_ARGS(&v->ctl));
                v->root = g_compositor.CreateContainerVisual();
                v->root.Size({(float)v->w, (float)v->h});
                v->root.IsVisible(true);
                c->put_RootVisualTarget(v->root.as<::IUnknown>().get());
                ComPtr<ICoreWebView2Controller2> c2;
                if (SUCCEEDED(v->ctl.As(&c2))) c2->put_DefaultBackgroundColor({0, 0, 0, 0});
                ComPtr<ICoreWebView2Controller3> c3;
                if (SUCCEEDED(v->ctl.As(&c3))) { c3->put_ShouldDetectMonitorScaleChanges(FALSE); c3->put_RasterizationScale(1.0); c3->put_BoundsMode(COREWEBVIEW2_BOUNDS_MODE_USE_RAW_PIXELS); }
                v->ctl->put_Bounds({0, 0, v->w, v->h});
                v->ctl->put_IsVisible(TRUE);
                ComPtr<ICoreWebView2> web;
                v->ctl->get_CoreWebView2(&web);
                ComPtr<ICoreWebView2_8> w8;
                if (SUCCEEDED(web.As(&w8))) w8->put_IsMuted(s.muted);
                EventRegistrationToken t;
                web->add_NewWindowRequested(Callback<ICoreWebView2NewWindowRequestedEventHandler>([](ICoreWebView2 *, ICoreWebView2NewWindowRequestedEventArgs *a) -> HRESULT { a->put_Handled(TRUE); return S_OK; }).Get(), &t);
                web->add_NavigationCompleted(Callback<ICoreWebView2NavigationCompletedEventHandler>([](ICoreWebView2 *, ICoreWebView2NavigationCompletedEventArgs *a) -> HRESULT {
                    BOOL ok = TRUE; a->get_IsSuccess(&ok);
                    if (!ok) bm::post_event('B', "A browser overlay page did not load.");
                    return S_OK;
                }).Get(), &t);
                ComPtr<ICoreWebView2_4> w4; // overlays show pages, they do not save files
                if (SUCCEEDED(web.As(&w4))) w4->add_DownloadStarting(Callback<ICoreWebView2DownloadStartingEventHandler>([](ICoreWebView2 *, ICoreWebView2DownloadStartingEventArgs *a) -> HRESULT { a->put_Cancel(TRUE); return S_OK; }).Get(), &t);
                if (FAILED(web->Navigate(bm::wide(s.url).c_str()))) bm::post_event('B', "A browser overlay address is not valid.");

                auto item = wgc::GraphicsCaptureItem::CreateFromVisual(v->root);
                v->pool = wgc::Direct3D11CaptureFramePool::CreateFreeThreaded(g_rt_device, wgd::DirectXPixelFormat::B8G8R8A8UIntNormalized, 2, {v->w, v->h});
                std::weak_ptr<View> weak = v;
                v->token = v->pool.FrameArrived([weak](wgc::Direct3D11CaptureFramePool const &p, winrt::Windows::Foundation::IInspectable const &) {
                    try { if (auto s = weak.lock()) on_frame(s, p); } catch (winrt::hresult_error const &) {}
                });
                v->session = v->pool.CreateCaptureSession(item);
                ComPtr<CaptureSession5> newer; // absent before Windows 11 24H2
                if (SUCCEEDED(v->session.as<::IUnknown>()->QueryInterface(__uuidof(CaptureSession5), (void **)newer.GetAddressOf()))) newer->put_MinUpdateInterval(4000000 / v->fps);
                v->session.StartCapture();
            } catch (winrt::hresult_error const &e) {
                bm::post_event('B', "A browser overlay could not be captured: " + winrt::to_string(e.message()));
            }
            return S_OK;
        }).Get());
}
} // namespace

namespace bm {
void webview_environment(std::function<void(ICoreWebView2Environment *)> done) {
    if (g_env || g_env_failed) { done(g_env.Get()); return; }
    g_waiting.push_back(std::move(done));
    if (g_env_pending) return;
    g_env_pending = true;
    auto finish = [](ICoreWebView2Environment *e) {
        g_env = e; g_env_failed = !e; g_env_pending = false;
        auto w = std::move(g_waiting);
        g_waiting.clear();
        for (auto &f : w) f(e);
    };
    auto opt = Microsoft::WRL::Make<CoreWebView2EnvironmentOptions>();
    // Our own page comes from a folder under a made-up name. Without the rule
    // the browser first asks the network for that name, which takes two seconds.
    opt->put_AdditionalBrowserArguments(L"--autoplay-policy=no-user-gesture-required --disable-features=CalculateNativeWinOcclusion --host-resolver-rules=\"MAP panel.bloodmilk.example ~NOTFOUND\"");
    HRESULT hr = CreateCoreWebView2EnvironmentWithOptions(nullptr, (data_dir() + L"\\webview").c_str(), opt.Get(),
        Callback<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>([finish](HRESULT hr, ICoreWebView2Environment *e) -> HRESULT { finish(SUCCEEDED(hr) ? e : nullptr); return S_OK; }).Get());
    if (FAILED(hr)) finish(nullptr);
}
void webview_release() { g_env.Reset(); }

void browser_host_message(WPARAM slot) {
    if (slot >= BM_BROWSERS) return;
    if (auto old = std::move(g_views[slot])) old->close();
    Slot s;
    { std::lock_guard<std::mutex> g(g_slot_lock); s = g_slots[slot]; }
    if (!s.wanted) return;
    try {
        if (!graphics()) { post_event('B', "Browser overlays could not start the graphics capture."); return; }
    } catch (winrt::hresult_error const &) { post_event('B', "Browser overlays are not supported on this version of Windows."); return; }
    auto v = std::make_shared<View>();
    v->w = s.w; v->h = s.h; v->fps = s.fps; v->out = s.pixels;
    g_views[slot] = v;
    webview_environment([slot, s, v](ICoreWebView2Environment *env) { if (g_views[slot] == v) start_view((int)slot, s, v, env); });
}
void browser_host_stop() {
    for (auto &v : g_views) if (auto old = std::move(v)) old->close();
    g_compositor = nullptr; g_rt_device = nullptr;
}
} // namespace bm

extern "C" {
int32_t bm_browser_open(int32_t slot, const uint8_t *url, size_t len, int32_t w, int32_t h, int32_t fps, int32_t muted) {
    if (slot < 0 || slot >= BM_BROWSERS || w < 16 || h < 16 || w > 4096 || h > 4096) return bm::fail("bad browser overlay size");
    {
        std::lock_guard<std::mutex> g(g_slot_lock);
        g_slots[slot] = {bm::str(url, len), w, h, std::max(1, std::min(fps, 120)), muted, true, std::make_shared<Pixels>()};
    }
    PostMessageW(bm::host_hidden_window(), bm::WM_BM_BROWSER, slot, 0);
    return 0;
}
void bm_browser_close(int32_t slot) {
    if (slot < 0 || slot >= BM_BROWSERS) return;
    { std::lock_guard<std::mutex> g(g_slot_lock); g_slots[slot] = {}; }
    if (g_uploaded[slot].id) bm_tex_free(g_uploaded[slot].id);
    g_uploaded[slot] = {};
    PostMessageW(bm::host_hidden_window(), bm::WM_BM_BROWSER, slot, 0);
}
int32_t bm_browser_texture(int32_t slot) {
    if (slot < 0 || slot >= BM_BROWSERS) return 0;
    std::shared_ptr<Pixels> p;
    { std::lock_guard<std::mutex> g(g_slot_lock); p = g_slots[slot].pixels; }
    Uploaded &u = g_uploaded[slot];
    if (!p) return 0;
    std::lock_guard<std::mutex> g(p->lock);
    if (p->fresh) {
        if (u.w != p->w || u.h != p->h) {
            if (u.id) bm_tex_free(u.id);
            u = {bm_tex_data(p->w, p->h, BM_FMT_BGRA8), p->w, p->h};
            if (u.id < 0) { u = {}; return 0; }
        }
        if (!bm::gpu_upload_rows(u.id, p->data.data(), (size_t)p->w * 4)) p->fresh = false;
    }
    return u.id;
}
}
