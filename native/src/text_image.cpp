// Text through DirectWrite, images through WIC. Results are premultiplied BGRA.
#include "internal.h"
#include <condition_variable>
#include <mutex>
#include <thread>
#include <d2d1_1.h>
#include <dwrite_1.h>
#include <wincodec.h>
#include <wrl/client.h>
#include <algorithm>
#include <cmath>
#include <vector>

using Microsoft::WRL::ComPtr;

namespace {
ComPtr<ID2D1Factory> g_d2d;
ComPtr<IDWriteFactory> g_dw;
bool g_com;

IWICImagingFactory *wic() {
    static ComPtr<IWICImagingFactory> f;
    if (!g_com) { CoInitializeEx(nullptr, COINIT_MULTITHREADED); g_com = true; }
    if (!f) CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&f));
    return f.Get();
}
int upload(IWICBitmapSource *src, UINT w, UINT h) {
    std::vector<uint8_t> px((size_t)w * h * 4);
    if (FAILED(src->CopyPixels(nullptr, w * 4, (UINT)px.size(), px.data()))) return bm::fail("could not read the picture");
    int id = bm_tex_data((int)w, (int)h, BM_FMT_BGRA8);
    if (id > 0 && bm::gpu_upload_rows(id, px.data(), (size_t)w * 4)) { bm_tex_free(id); return -1; }
    return id;
}
} // namespace

bool bm::save_png(const std::wstring &path, int w, int h, const uint8_t *bgra) {
    std::vector<uint8_t> rgb((size_t)w * h * 3);
    for (size_t i = 0; i < (size_t)w * h; i++) memcpy(&rgb[i * 3], &bgra[i * 4], 3);
    ComPtr<IWICStream> s; ComPtr<IWICBitmapEncoder> e; ComPtr<IWICBitmapFrameEncode> f;
    if (!wic() || FAILED(wic()->CreateStream(&s)) || FAILED(s->InitializeFromFilename(path.c_str(), GENERIC_WRITE)) ||
        FAILED(wic()->CreateEncoder(GUID_ContainerFormatPng, nullptr, &e)) || FAILED(e->Initialize(s.Get(), WICBitmapEncoderNoCache)) ||
        FAILED(e->CreateNewFrame(&f, nullptr)) || FAILED(f->Initialize(nullptr))) { bm::fail("could not save the screenshot"); return false; }
    WICPixelFormatGUID pf = GUID_WICPixelFormat24bppBGR;
    f->SetSize(w, h); f->SetPixelFormat(&pf);
    return SUCCEEDED(f->WritePixels(h, w * 3, (UINT)rgb.size(), rgb.data())) && SUCCEEDED(f->Commit()) && SUCCEEDED(e->Commit());
}

// ---- Preview for the control panel ----
namespace {
std::thread g_maker; std::mutex g_maker_lock; std::condition_variable g_maker_work;
std::vector<uint8_t> g_next; int g_next_w, g_next_h; bool g_maker_busy, g_maker_stop;

std::string base64(const uint8_t *p, size_t n) {
    static const char *abc = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    std::string s; s.reserve((n + 2) / 3 * 4);
    for (size_t i = 0; i < n; i += 3) {
        const uint32_t v = p[i] << 16 | (i + 1 < n ? p[i + 1] << 8 : 0) | (i + 2 < n ? p[i + 2] : 0);
        s += abc[v >> 18]; s += abc[v >> 12 & 63]; s += i + 1 < n ? abc[v >> 6 & 63] : '='; s += i + 2 < n ? abc[v & 63] : '=';
    }
    return s;
}
bool jpeg(IWICImagingFactory *f, int w, int h, const std::vector<uint8_t> &bgra, std::string &out) {
    std::vector<uint8_t> rgb((size_t)w * h * 3);
    for (size_t i = 0; i < (size_t)w * h; i++) memcpy(&rgb[i * 3], &bgra[i * 4], 3);
    ComPtr<IStream> s; ComPtr<IWICBitmapEncoder> e; ComPtr<IWICBitmapFrameEncode> fr; ComPtr<IPropertyBag2> bag;
    if (FAILED(CreateStreamOnHGlobal(nullptr, TRUE, &s)) || FAILED(f->CreateEncoder(GUID_ContainerFormatJpeg, nullptr, &e)) ||
        FAILED(e->Initialize(s.Get(), WICBitmapEncoderNoCache)) || FAILED(e->CreateNewFrame(&fr, &bag))) return false;
    PROPBAG2 name{}; name.pstrName = const_cast<LPOLESTR>(L"ImageQuality");
    VARIANT v; VariantInit(&v); v.vt = VT_R4; v.fltVal = .8f;
    bag->Write(1, &name, &v);
    WICPixelFormatGUID pf = GUID_WICPixelFormat24bppBGR;
    if (FAILED(fr->Initialize(bag.Get())) || FAILED(fr->SetSize(w, h)) || FAILED(fr->SetPixelFormat(&pf)) ||
        FAILED(fr->WritePixels(h, w * 3, (UINT)rgb.size(), rgb.data())) || FAILED(fr->Commit()) || FAILED(e->Commit())) return false;
    HGLOBAL g = nullptr; STATSTG st{};
    if (FAILED(GetHGlobalFromStream(s.Get(), &g)) || FAILED(s->Stat(&st, STATFLAG_NONAME))) return false;
    const void *p = GlobalLock(g);
    if (p) out = base64((const uint8_t *)p, (size_t)st.cbSize.QuadPart);
    GlobalUnlock(g);
    return p != nullptr;
}
void maker() {
    CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    {
        ComPtr<IWICImagingFactory> f;
        CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&f));
        std::vector<uint8_t> px;
        for (bool done = false;; done = true) {
            int w, h;
            {
                std::unique_lock<std::mutex> l(g_maker_lock);
                if (done) g_maker_busy = false;
                g_maker_work.wait(l, [] { return g_maker_stop || g_maker_busy; });
                if (g_maker_stop) break;
                px.swap(g_next); w = g_next_w; h = g_next_h;
            }
            std::string b64;
            if (f && jpeg(f.Get(), w, h, px, b64)) {
                const std::string j = "{\"t\":\"preview\",\"jpg\":\"" + b64 + "\"}";
                bm_panel_send((const uint8_t *)j.data(), j.size());
            }
        }
    }
    CoUninitialize();
}
} // namespace
void bm::send_preview(int w, int h, const uint8_t *bgra) {
    std::lock_guard<std::mutex> l(g_maker_lock);
    if (g_maker_busy) return;
    if (!g_maker.joinable()) { g_maker_stop = false; g_maker = std::thread(maker); }
    g_next.assign(bgra, bgra + (size_t)w * h * 4); g_next_w = w; g_next_h = h;
    g_maker_busy = true;
    g_maker_work.notify_one();
}
void bm::stop_preview() {
    if (!g_maker.joinable()) return;
    { std::lock_guard<std::mutex> l(g_maker_lock); g_maker_stop = true; }
    g_maker_work.notify_one();
    g_maker.join();
}

extern "C" {
int32_t bm_text_texture(const uint8_t *text, size_t len, const uint8_t *font, size_t fn, float px, int32_t weight, int32_t italic, float spacing, int32_t *w, int32_t *h) {
    if (!wic()) return bm::fail("Windows Imaging is not available");
    if (!g_d2d) D2D1CreateFactory(D2D1_FACTORY_TYPE_SINGLE_THREADED, g_d2d.GetAddressOf());
    if (!g_dw) DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, __uuidof(IDWriteFactory), (IUnknown **)g_dw.GetAddressOf());
    if (!g_d2d || !g_dw) return bm::fail("DirectWrite is not available");
    const std::wstring t = bm::wide(bm::str(text, len)), f = bm::wide(bm::str(font, fn));
    px = std::fmin(std::fmax(px, 6.f), 1000.f);
    ComPtr<IDWriteTextFormat> fmt; ComPtr<IDWriteTextLayout> lay;
    if (FAILED(g_dw->CreateTextFormat(f.empty() ? L"Segoe UI" : f.c_str(), nullptr, (DWRITE_FONT_WEIGHT)std::max(100, std::min(weight, 950)),
                                      italic ? DWRITE_FONT_STYLE_ITALIC : DWRITE_FONT_STYLE_NORMAL, DWRITE_FONT_STRETCH_NORMAL, px, L"", &fmt)) ||
        FAILED(g_dw->CreateTextLayout(t.c_str(), (UINT32)t.size(), fmt.Get(), 8000, 4000, &lay))) return bm::fail("could not lay out the text");
    lay->SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP);
    ComPtr<IDWriteTextLayout1> lay1;
    if (spacing != 0 && SUCCEEDED(lay.As(&lay1))) lay1->SetCharacterSpacing(0, spacing * px, 0, {0, (UINT32)t.size()});
    DWRITE_TEXT_METRICS m{};
    lay->GetMetrics(&m);
    // A long scrolling message can be wider than a texture. Draw it smaller and
    // report the size it stands for.
    const float widest = 16000.f, full = m.width + px * 0.7f;
    if (full > widest && px > 7.f) {
        const float k = std::fmax(widest * 0.98f / full, 6.f / px);
        const int id = bm_text_texture(text, len, font, fn, px * k, weight, italic, spacing, w, h);
        if (id > 0) { *w = (int32_t)(*w / k); *h = (int32_t)(*h / k); }
        return id;
    }
    // Room for the shader's outline and glow.
    const float pad = std::ceil(px * 0.35f);
    const UINT tw = (UINT)std::fmin(std::ceil(m.width) + pad * 2, 16384.f), th = (UINT)std::fmin(std::ceil(m.height) + pad * 2, 4096.f);
    lay->SetMaxWidth(std::ceil(m.width) + 1); lay->SetTextAlignment(DWRITE_TEXT_ALIGNMENT_CENTER);
    ComPtr<IWICBitmap> bmp; ComPtr<ID2D1RenderTarget> rt; ComPtr<ID2D1SolidColorBrush> white;
    if (FAILED(wic()->CreateBitmap(tw, th, GUID_WICPixelFormat32bppPBGRA, WICBitmapCacheOnLoad, &bmp)) ||
        FAILED(g_d2d->CreateWicBitmapRenderTarget(bmp.Get(), D2D1::RenderTargetProperties(D2D1_RENDER_TARGET_TYPE_DEFAULT, D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED)), &rt)) ||
        FAILED(rt->CreateSolidColorBrush(D2D1::ColorF(1, 1, 1, 1), &white))) return bm::fail("could not draw the text");
    rt->SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);
    rt->BeginDraw();
    rt->Clear(D2D1::ColorF(0, 0, 0, 0));
    rt->DrawTextLayout({pad, pad}, lay.Get(), white.Get(), D2D1_DRAW_TEXT_OPTIONS_ENABLE_COLOR_FONT);
    if (FAILED(rt->EndDraw())) return bm::fail("could not draw the text");
    *w = (int32_t)tw; *h = (int32_t)th;
    return upload(bmp.Get(), tw, th);
}

} // extern "C"

namespace {
std::string fonts() {
    ComPtr<IDWriteFactory> dw; // this runs on a thread of its own
    DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, __uuidof(IDWriteFactory), (IUnknown **)dw.GetAddressOf());
    ComPtr<IDWriteFontCollection> all;
    if (!dw || FAILED(dw->GetSystemFontCollection(&all, TRUE))) return "";
    std::vector<std::wstring> names;
    for (UINT32 i = 0; i < all->GetFontFamilyCount(); i++) {
        ComPtr<IDWriteFontFamily> f; ComPtr<IDWriteLocalizedStrings> s;
        if (FAILED(all->GetFontFamily(i, &f)) || FAILED(f->GetFamilyNames(&s))) continue;
        UINT32 at = 0, n = 0; BOOL has = FALSE;
        s->FindLocaleName(L"en-us", &at, &has);
        if (!has) at = 0;
        if (FAILED(s->GetStringLength(at, &n))) continue;
        std::wstring name(n + 1, 0);
        if (SUCCEEDED(s->GetString(at, &name[0], n + 1))) { name.resize(n); names.push_back(name); }
    }
    std::sort(names.begin(), names.end(), [](auto &a, auto &b) { return _wcsicmp(a.c_str(), b.c_str()) < 0; });
    std::string list;
    for (auto &n : names) { const std::string u = bm::utf8(n); if (list.size() + u.size() < 200000) list += "\n" + u; }
    return list;
}
struct Finder { std::thread t; ~Finder() { if (t.joinable()) t.join(); } } g_finder;
} // namespace

extern "C" {
void bm_look_up(void) {
    if (g_finder.t.joinable()) g_finder.t.join();
    g_finder.t = std::thread([] { bm::post_event('F', std::to_string(bm_driver_limit()) + fonts()); });
}

int32_t bm_card_texture(const uint8_t *text, size_t len, float px, int32_t *w, int32_t *h) {
    if (!wic()) return bm::fail("Windows Imaging is not available");
    if (!g_d2d) D2D1CreateFactory(D2D1_FACTORY_TYPE_SINGLE_THREADED, g_d2d.GetAddressOf());
    if (!g_dw) DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, __uuidof(IDWriteFactory), (IUnknown **)g_dw.GetAddressOf());
    if (!g_d2d || !g_dw) return bm::fail("DirectWrite is not available");
    px = std::fmin(std::fmax(px, 8.f), 100.f);
    ComPtr<IDWriteTextFormat> plain, bold;
    g_dw->CreateTextFormat(L"Segoe UI", nullptr, DWRITE_FONT_WEIGHT_NORMAL, DWRITE_FONT_STYLE_NORMAL, DWRITE_FONT_STRETCH_NORMAL, px, L"", &plain);
    g_dw->CreateTextFormat(L"Segoe UI", nullptr, DWRITE_FONT_WEIGHT_BOLD, DWRITE_FONT_STYLE_NORMAL, DWRITE_FONT_STRETCH_NORMAL, px, L"", &bold);
    if (!plain || !bold) return bm::fail("could not lay out the card");
    struct Cell { ComPtr<IDWriteTextLayout> key, label; bool head = false; };
    struct Column { std::vector<Cell> rows; float key = 0, label = 0; };
    auto lay = [&](const std::wstring &t, IDWriteTextFormat *f, float &widest) {
        ComPtr<IDWriteTextLayout> l;
        g_dw->CreateTextLayout(t.c_str(), (UINT32)t.size(), f, 4000, 200, &l);
        DWRITE_TEXT_METRICS m{};
        if (l) { l->SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP); l->GetMetrics(&m); }
        widest = std::fmax(widest, m.widthIncludingTrailingWhitespace);
        return l;
    };
    std::vector<Column> cols(1);
    const std::wstring all = bm::wide(bm::str(text, len));
    for (size_t at = 0; at <= all.size();) {
        const size_t end = std::min(all.find(L'\n', at), all.size());
        const std::wstring line = all.substr(at, end - at);
        at = end + 1;
        if (line == L"---") { cols.emplace_back(); continue; }
        Column &c = cols.back();
        Cell cell;
        const size_t tab = line.find(L'\t');
        float wide = 0;
        if (line.rfind(L"# ", 0) == 0) { cell.head = true; cell.key = lay(line.substr(2), bold.Get(), wide); }
        else if (tab != std::wstring::npos) { cell.key = lay(line.substr(0, tab), bold.Get(), c.key); cell.label = lay(line.substr(tab + 1), plain.Get(), c.label); }
        else cell.key = lay(line, plain.Get(), wide);
        c.label = std::fmax(c.label, wide - c.key - px * 0.8f);
        c.rows.push_back(cell);
    }
    const float step = std::ceil(px * 1.55f), pad = std::ceil(px * 1.2f), gap = px * 0.8f, between = px * 2.2f;
    size_t rows = 0;
    float total = pad * 2 - between;
    for (auto &c : cols) { rows = std::max(rows, c.rows.size()); total += c.key + gap + c.label + between; }
    const UINT tw = (UINT)std::clamp(std::ceil(total), 16.f, 8192.f), th = (UINT)std::clamp(rows * step + pad * 2, 16.f, 4096.f);
    ComPtr<IWICBitmap> bmp; ComPtr<ID2D1RenderTarget> rt; ComPtr<ID2D1SolidColorBrush> brush;
    if (FAILED(wic()->CreateBitmap(tw, th, GUID_WICPixelFormat32bppPBGRA, WICBitmapCacheOnLoad, &bmp)) ||
        FAILED(g_d2d->CreateWicBitmapRenderTarget(bmp.Get(), D2D1::RenderTargetProperties(D2D1_RENDER_TARGET_TYPE_DEFAULT, D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED)), &rt)) ||
        FAILED(rt->CreateSolidColorBrush(D2D1::ColorF(0.07f, 0.035f, 0.05f, 0.9f), &brush))) return bm::fail("could not draw the card");
    rt->SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);
    rt->BeginDraw();
    rt->Clear(D2D1::ColorF(0, 0, 0, 0));
    rt->FillRoundedRectangle(D2D1::RoundedRect(D2D1::RectF(0, 0, (float)tw, (float)th), px * 0.7f, px * 0.7f), brush.Get());
    float x = pad;
    for (auto &c : cols) {
        float y = pad;
        for (auto &r : c.rows) {
            const bool pair = r.label != nullptr;
            brush->SetColor(r.head ? D2D1::ColorF(1.f, 0.42f, 0.4f) : pair ? D2D1::ColorF(1.f, 0.86f, 0.78f) : D2D1::ColorF(0.93f, 0.88f, 0.88f));
            if (r.key) rt->DrawTextLayout({x, y}, r.key.Get(), brush.Get());
            brush->SetColor(D2D1::ColorF(0.93f, 0.88f, 0.88f));
            if (pair) rt->DrawTextLayout({x + c.key + gap, y}, r.label.Get(), brush.Get());
            y += step;
        }
        x += c.key + gap + c.label + between;
    }
    if (FAILED(rt->EndDraw())) return bm::fail("could not draw the card");
    *w = (int32_t)tw; *h = (int32_t)th;
    return upload(bmp.Get(), tw, th);
}

int32_t bm_image_texture(const uint8_t *path, size_t len, int32_t *w, int32_t *h) {
    ComPtr<IWICBitmapDecoder> d; ComPtr<IWICBitmapFrameDecode> f; ComPtr<IWICBitmapSource> src;
    if (!wic() || FAILED(wic()->CreateDecoderFromFilename(bm::wide(bm::str(path, len)).c_str(), nullptr, GENERIC_READ, WICDecodeMetadataCacheOnDemand, &d)) || FAILED(d->GetFrame(0, &f)))
        return bm::fail("could not open the picture");
    UINT iw = 0, ih = 0;
    f->GetSize(&iw, &ih);
    if (!iw || !ih) return bm::fail("the picture is empty");
    src = f;
    const double k = std::fmin(1.0, 4096.0 / std::max(iw, ih));
    if (k < 1) {
        ComPtr<IWICBitmapScaler> sc;
        iw = std::max(1u, (UINT)(iw * k)); ih = std::max(1u, (UINT)(ih * k));
        if (FAILED(wic()->CreateBitmapScaler(&sc)) || FAILED(sc->Initialize(f.Get(), iw, ih, WICBitmapInterpolationModeFant))) return bm::fail("could not resize the picture");
        src = sc;
    }
    ComPtr<IWICFormatConverter> c;
    if (FAILED(wic()->CreateFormatConverter(&c)) || FAILED(c->Initialize(src.Get(), GUID_WICPixelFormat32bppPBGRA, WICBitmapDitherTypeNone, nullptr, 0, WICBitmapPaletteTypeCustom))) return bm::fail("could not convert the picture");
    *w = (int32_t)iw; *h = (int32_t)ih;
    return upload(c.Get(), iw, ih);
}
}
