// Text through DirectWrite, images through WIC. Results are premultiplied BGRA.
#include "internal.h"
#include <d2d1_1.h>
#include <dwrite.h>
#include <wincodec.h>
#include <wrl/client.h>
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

extern "C" {
int32_t bm_text_texture(const uint8_t *text, size_t len, const uint8_t *font, size_t fn, float px, int32_t weight, int32_t italic, int32_t *w, int32_t *h) {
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
    DWRITE_TEXT_METRICS m{};
    lay->GetMetrics(&m);
    // Room for the shader's outline and glow.
    const float pad = std::ceil(px * 0.35f);
    const UINT tw = (UINT)std::fmin(std::ceil(m.width) + pad * 2, 8192.f), th = (UINT)std::fmin(std::ceil(m.height) + pad * 2, 4096.f);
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
