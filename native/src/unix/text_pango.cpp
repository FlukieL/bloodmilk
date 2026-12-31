// Text through Pango and pictures through GdkPixbuf, on Linux. Results are premultiplied BGRA.
#include "../internal.h"
#include <gdk-pixbuf/gdk-pixbuf.h>
#include <pango/pangocairo.h>
#include <algorithm>
#include <cmath>
#include <memory>
#include <thread>
#include <vector>

namespace {
int upload(cairo_surface_t *s, int w, int h) { // Cairo's ARGB32 is BGRA in memory
    cairo_surface_flush(s);
    int id = bm_tex_data(w, h, BM_FMT_BGRA8);
    if (id > 0 && bm::gpu_upload_rows(id, cairo_image_surface_get_data(s), (size_t)cairo_image_surface_get_stride(s))) { bm_tex_free(id); id = -1; }
    return id;
}
PangoFontDescription *font_of(const std::string &family, float px, int weight, bool italic) {
    PangoFontDescription *d = pango_font_description_new();
    pango_font_description_set_family(d, family.empty() || family == "Segoe UI" ? "sans-serif" : family.c_str()); // Segoe UI is the default in the settings
    pango_font_description_set_absolute_size(d, px * PANGO_SCALE);
    pango_font_description_set_weight(d, (PangoWeight)std::clamp(weight, 100, 950));
    if (italic) pango_font_description_set_style(d, PANGO_STYLE_ITALIC);
    return d;
}
struct Layout { // measures and draws one piece of text
    PangoLayout *l;
    int w = 0, h = 0;
    Layout(const std::string &text, const PangoFontDescription *f, float spacing = 0) {
        static PangoContext *ctx = pango_font_map_create_context(pango_cairo_font_map_get_default());
        l = pango_layout_new(ctx);
        pango_layout_set_font_description(l, f);
        char *clean = g_utf8_make_valid(text.data(), (gssize)text.size());
        pango_layout_set_text(l, clean, -1);
        g_free(clean);
        if (spacing != 0) {
            PangoAttrList *a = pango_attr_list_new();
            pango_attr_list_insert(a, pango_attr_letter_spacing_new((int)(spacing * PANGO_SCALE)));
            pango_layout_set_attributes(l, a);
            pango_attr_list_unref(a);
        }
        pango_layout_set_alignment(l, PANGO_ALIGN_CENTER);
        pango_layout_get_pixel_size(l, &w, &h);
    }
    Layout(const Layout &) = delete;
    ~Layout() { g_object_unref(l); }
};
} // namespace

bool bm::save_png(const Path &path, int w, int h, const uint8_t *bgra) {
    std::vector<uint8_t> rgb((size_t)w * h * 3);
    for (size_t i = 0; i < (size_t)w * h; i++) { rgb[i * 3] = bgra[i * 4 + 2]; rgb[i * 3 + 1] = bgra[i * 4 + 1]; rgb[i * 3 + 2] = bgra[i * 4]; }
    GdkPixbuf *p = gdk_pixbuf_new_from_data(rgb.data(), GDK_COLORSPACE_RGB, FALSE, 8, w, h, w * 3, nullptr, nullptr);
    const bool ok = p && gdk_pixbuf_save(p, path.c_str(), "png", nullptr, nullptr);
    if (p) g_object_unref(p);
    if (!ok) fail("could not save the screenshot");
    return ok;
}

std::vector<uint8_t> bm::jpeg(int w, int h, const uint8_t *bgra) {
    std::vector<uint8_t> rgb((size_t)w * h * 3), out;
    for (size_t i = 0; i < (size_t)w * h; i++) { rgb[i * 3] = bgra[i * 4 + 2]; rgb[i * 3 + 1] = bgra[i * 4 + 1]; rgb[i * 3 + 2] = bgra[i * 4]; }
    GdkPixbuf *p = gdk_pixbuf_new_from_data(rgb.data(), GDK_COLORSPACE_RGB, FALSE, 8, w, h, w * 3, nullptr, nullptr);
    char *data = nullptr; gsize n = 0;
    if (p && gdk_pixbuf_save_to_buffer(p, &data, &n, "jpeg", nullptr, "quality", "80", nullptr)) out.assign(data, data + n);
    g_free(data);
    if (p) g_object_unref(p);
    return out;
}

extern "C" {
int32_t bm_text_texture(const uint8_t *text, size_t len, const uint8_t *font, size_t fn, float px, int32_t weight, int32_t italic, float spacing, int32_t *w, int32_t *h) {
    px = std::clamp(px, 6.f, 1000.f);
    PangoFontDescription *f = font_of(bm::str(font, fn), px, weight, italic != 0);
    Layout t(bm::str(text, len), f, spacing * px);
    pango_font_description_free(f);
    // A long scrolling message can be wider than a texture. Draw it smaller and
    // report the size it stands for.
    const float widest = 16000.f, full = (float)t.w + px * 0.7f;
    if (full > widest && px > 7.f) {
        const float k = std::max(widest * 0.98f / full, 6.f / px);
        const int id = bm_text_texture(text, len, font, fn, px * k, weight, italic, spacing, w, h);
        if (id > 0) { *w = (int32_t)(*w / k); *h = (int32_t)(*h / k); }
        return id;
    }
    const int pad = (int)std::ceil(px * 0.35f); // room for the shader's outline and glow
    const int tw = std::min(t.w + pad * 2, 16384), th = std::min(t.h + pad * 2, 4096);
    cairo_surface_t *s = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, tw, th);
    cairo_t *c = cairo_create(s);
    cairo_set_source_rgb(c, 1, 1, 1);
    cairo_move_to(c, pad, pad);
    pango_cairo_show_layout(c, t.l);
    cairo_destroy(c);
    *w = tw; *h = th;
    const int id = upload(s, tw, th);
    cairo_surface_destroy(s);
    return id;
}

int32_t bm_card_texture(const uint8_t *text, size_t len, float px, int32_t *w, int32_t *h) {
    px = std::clamp(px, 8.f, 100.f);
    PangoFontDescription *plain = font_of("", px, 400, false), *bold = font_of("", px, 700, false);
    struct Cell { std::unique_ptr<Layout> key, label; bool head = false; };
    struct Column { std::vector<Cell> rows; float key = 0, label = 0; };
    std::vector<Column> cols(1);
    const std::string all = bm::str(text, len);
    for (size_t at = 0; at <= all.size();) {
        const size_t end = std::min(all.find('\n', at), all.size());
        const std::string line = all.substr(at, end - at);
        at = end + 1;
        if (line == "---") { cols.emplace_back(); continue; }
        Column &c = cols.back();
        Cell cell;
        auto lay = [](const std::string &t, PangoFontDescription *f, float &widest) { auto l = std::make_unique<Layout>(t, f); widest = std::max(widest, (float)l->w); return l; };
        const size_t tab = line.find('\t');
        float wide = 0;
        if (line.rfind("# ", 0) == 0) { cell.head = true; cell.key = lay(line.substr(2), bold, wide); }
        else if (tab != std::string::npos) { cell.key = lay(line.substr(0, tab), bold, c.key); cell.label = lay(line.substr(tab + 1), plain, c.label); }
        else cell.key = lay(line, plain, wide);
        c.label = std::max(c.label, wide - c.key - px * 0.8f);
        c.rows.push_back(std::move(cell));
    }
    pango_font_description_free(plain); pango_font_description_free(bold);
    const float step = std::ceil(px * 1.55f), pad = std::ceil(px * 1.2f), gap = px * 0.8f, between = px * 2.2f;
    size_t rows = 0;
    float total = pad * 2 - between;
    for (auto &c : cols) { rows = std::max(rows, c.rows.size()); total += c.key + gap + c.label + between; }
    const int tw = (int)std::clamp(std::ceil(total), 16.f, 8192.f), th = (int)std::clamp((float)rows * step + pad * 2, 16.f, 4096.f);
    cairo_surface_t *s = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, tw, th);
    cairo_t *c = cairo_create(s);
    const double r = px * 0.7;
    cairo_arc(c, tw - r, r, r, -G_PI_2, 0); cairo_arc(c, tw - r, th - r, r, 0, G_PI_2);
    cairo_arc(c, r, th - r, r, G_PI_2, G_PI); cairo_arc(c, r, r, r, G_PI, 3 * G_PI_2);
    cairo_set_source_rgba(c, 0.07, 0.035, 0.05, 0.9);
    cairo_fill(c);
    float x = pad;
    for (auto &col : cols) {
        float y = pad;
        for (auto &row : col.rows) {
            const bool pair = row.label != nullptr;
            if (row.head) cairo_set_source_rgb(c, 1, 0.42, 0.4); else if (pair) cairo_set_source_rgb(c, 1, 0.86, 0.78); else cairo_set_source_rgb(c, 0.93, 0.88, 0.88);
            cairo_move_to(c, x, y);
            pango_cairo_show_layout(c, row.key->l);
            cairo_set_source_rgb(c, 0.93, 0.88, 0.88);
            if (pair) { cairo_move_to(c, x + col.key + gap, y); pango_cairo_show_layout(c, row.label->l); }
            y += step;
        }
        x += col.key + gap + col.label + between;
    }
    cairo_destroy(c);
    *w = tw; *h = th;
    const int id = upload(s, tw, th);
    cairo_surface_destroy(s);
    return id;
}

int32_t bm_image_texture(const uint8_t *path, size_t len, int32_t *w, int32_t *h) {
    const std::string file = bm::str(path, len);
    GdkPixbuf *raw = gdk_pixbuf_new_from_file(file.c_str(), nullptr);
    if (!raw) return bm::fail("could not open the picture");
    int iw = gdk_pixbuf_get_width(raw), ih = gdk_pixbuf_get_height(raw);
    if (const double k = 4096.0 / std::max(iw, ih); k < 1) {
        iw = std::max(1, (int)(iw * k)); ih = std::max(1, (int)(ih * k));
        GdkPixbuf *small = gdk_pixbuf_scale_simple(raw, iw, ih, GDK_INTERP_BILINEAR);
        g_object_unref(raw);
        if (!(raw = small)) return bm::fail("could not resize the picture");
    }
    const int n = gdk_pixbuf_get_n_channels(raw), stride = gdk_pixbuf_get_rowstride(raw);
    const guint8 *src = gdk_pixbuf_read_pixels(raw);
    std::vector<uint8_t> px((size_t)iw * ih * 4);
    for (int y = 0; y < ih; y++) for (int x = 0; x < iw; x++) {
        const guint8 *p = src + (size_t)y * stride + x * n; uint8_t *o = &px[((size_t)y * iw + x) * 4];
        const int a = n == 4 ? p[3] : 255;
        o[0] = (uint8_t)(p[2] * a / 255); o[1] = (uint8_t)(p[1] * a / 255); o[2] = (uint8_t)(p[0] * a / 255); o[3] = (uint8_t)a;
    }
    g_object_unref(raw);
    int id = bm_tex_data(iw, ih, BM_FMT_BGRA8);
    if (id > 0 && bm::gpu_upload_rows(id, px.data(), (size_t)iw * 4)) { bm_tex_free(id); return -1; }
    *w = iw; *h = ih;
    return id;
}

void bm_look_up(void) {
    static struct Finder { std::thread t; ~Finder() { if (t.joinable()) t.join(); } } finder;
    if (finder.t.joinable()) finder.t.join();
    finder.t = std::thread([] {
        PangoFontMap *map = pango_cairo_font_map_new(); // this thread's own
        PangoFontFamily **all = nullptr; int n = 0;
        pango_font_map_list_families(map, &all, &n);
        std::vector<std::string> names;
        for (int i = 0; i < n; i++) names.push_back(pango_font_family_get_name(all[i]));
        g_free(all); g_object_unref(map);
        std::sort(names.begin(), names.end(), [](auto &a, auto &b) { return g_ascii_strcasecmp(a.c_str(), b.c_str()) < 0; });
        std::string list = "0";
        for (auto &s : names) if (list.size() + s.size() < 200000) list += "\n" + s;
        bm::post_event('F', list);
    });
}
}
