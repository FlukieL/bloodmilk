// Text through Core Text and pictures through ImageIO, on macOS. Results are premultiplied BGRA.
#include "../internal.h"
#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <algorithm>
#include <cmath>
#include <thread>
#include <vector>

namespace {
constexpr uint32_t BGRA = (uint32_t)kCGImageAlphaPremultipliedFirst | (uint32_t)kCGBitmapByteOrder32Little;

// A picture in memory to draw on, with y going down like everywhere else in Bloodmilk.
struct Canvas {
    std::vector<uint8_t> px; int w, h; CGContextRef c;
    Canvas(int w, int h) : px((size_t)w * h * 4), w(w), h(h) {
        CGColorSpaceRef s = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        c = CGBitmapContextCreate(px.data(), w, h, 8, (size_t)w * 4, s, BGRA);
        CGColorSpaceRelease(s);
    }
    Canvas(const Canvas &) = delete;
    ~Canvas() { if (c) CGContextRelease(c); }
    int upload() {
        CGContextFlush(c);
        int id = bm_tex_data(w, h, BM_FMT_BGRA8);
        if (id > 0 && bm::gpu_upload_rows(id, px.data(), (size_t)w * 4)) { bm_tex_free(id); return -1; }
        return id;
    }
};

NSFont *font_of(const std::string &family, float px, int weight, bool italic) {
    // 100 to 950 as in CSS, to AppKit's -1 to 1.
    static const CGFloat steps[] = {NSFontWeightUltraLight, NSFontWeightThin, NSFontWeightLight, NSFontWeightRegular, NSFontWeightMedium, NSFontWeightSemibold, NSFontWeightBold, NSFontWeightHeavy, NSFontWeightBlack};
    const CGFloat w = steps[std::clamp((weight + 50) / 100, 1, 9) - 1];
    NSFont *f = nil;
    if (!family.empty() && family != "Segoe UI") { // Segoe UI is the default in the settings
        NSMutableDictionary *traits = [@{NSFontWeightTrait : @(w)} mutableCopy];
        if (italic) traits[NSFontSymbolicTrait] = @(NSFontDescriptorTraitItalic);
        NSFontDescriptor *d = [NSFontDescriptor fontDescriptorWithFontAttributes:@{NSFontFamilyAttribute : @(family.c_str()) ?: @"", NSFontTraitsAttribute : traits}];
        f = [NSFont fontWithDescriptor:d size:px];
    }
    if (!f) {
        f = [NSFont systemFontOfSize:px weight:w];
        if (italic) f = [NSFont fontWithDescriptor:[f.fontDescriptor fontDescriptorWithSymbolicTraits:NSFontDescriptorTraitItalic] size:px] ?: f;
    }
    return f;
}

struct Text { // one or more centred lines
    std::vector<id> lines; std::vector<double> widths; double w = 0, h = 0, ascent = 0, step = 0;
    Text() {}
    Text(const std::string &s, NSFont *f, double spacing = 0) {
        NSString *all = [[NSString alloc] initWithBytes:s.data() length:s.size() encoding:NSUTF8StringEncoding] ?: @"";
        ascent = f.ascender; step = std::ceil(f.ascender - f.descender + f.leading);
        for (NSString *part in [all componentsSeparatedByString:@"\n"]) {
            NSDictionary *look = @{NSFontAttributeName : f, NSKernAttributeName : @(spacing), (id)kCTForegroundColorFromContextAttributeName : @YES};
            CTLineRef l = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)[[NSAttributedString alloc] initWithString:part attributes:look]);
            const double wide = CTLineGetTypographicBounds(l, nullptr, nullptr, nullptr);
            lines.push_back(CFBridgingRelease(l)); widths.push_back(wide);
            w = std::max(w, wide);
        }
        h = step * (double)lines.size();
    }
    bool empty() const { return lines.empty(); }
    void draw(Canvas &to, double x, double y) const {
        CGContextSetTextMatrix(to.c, CGAffineTransformIdentity);
        for (size_t i = 0; i < lines.size(); i++) {
            CGContextSetTextPosition(to.c, x + (w - widths[i]) / 2, to.h - (y + step * (double)i + ascent));
            CTLineDraw((__bridge CTLineRef)lines[i], to.c);
        }
    }
};
} // namespace

bool bm::save_png(const Path &path, int w, int h, const uint8_t *bgra) {
    @autoreleasepool {
        CGColorSpaceRef s = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef c = CGBitmapContextCreate((void *)bgra, w, h, 8, (size_t)w * 4, s, (uint32_t)kCGImageAlphaNoneSkipFirst | (uint32_t)kCGBitmapByteOrder32Little);
        CGColorSpaceRelease(s);
        CGImageRef img = c ? CGBitmapContextCreateImage(c) : nullptr;
        CGImageDestinationRef d = CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:@(path.c_str())], (__bridge CFStringRef)UTTypePNG.identifier, 1, nullptr);
        bool ok = false;
        if (img && d) { CGImageDestinationAddImage(d, img, nullptr); ok = CGImageDestinationFinalize(d); }
        if (d) CFRelease(d);
        if (img) CGImageRelease(img);
        if (c) CGContextRelease(c);
        if (!ok) fail("could not save the screenshot");
        return ok;
    }
}

std::vector<uint8_t> bm::jpeg(int w, int h, const uint8_t *bgra) {
    std::vector<uint8_t> out;
    @autoreleasepool {
        CGColorSpaceRef s = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef c = CGBitmapContextCreate((void *)bgra, w, h, 8, (size_t)w * 4, s, (uint32_t)kCGImageAlphaNoneSkipFirst | (uint32_t)kCGBitmapByteOrder32Little);
        CGColorSpaceRelease(s);
        CGImageRef img = c ? CGBitmapContextCreateImage(c) : nullptr;
        NSMutableData *data = [NSMutableData data];
        CGImageDestinationRef d = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data, (__bridge CFStringRef)UTTypeJPEG.identifier, 1, nullptr);
        if (img && d) {
            CGImageDestinationAddImage(d, img, (__bridge CFDictionaryRef)@{(__bridge NSString *)kCGImageDestinationLossyCompressionQuality: @0.8});
            if (CGImageDestinationFinalize(d)) out.assign((const uint8_t *)data.bytes, (const uint8_t *)data.bytes + data.length);
        }
        if (d) CFRelease(d);
        if (img) CGImageRelease(img);
        if (c) CGContextRelease(c);
    }
    return out;
}

extern "C" {
int32_t bm_text_texture(const uint8_t *text, size_t len, const uint8_t *font, size_t fn, float px, int32_t weight, int32_t italic, float spacing, int32_t *w, int32_t *h) {
    @autoreleasepool {
        px = std::clamp(px, 6.f, 1000.f);
        const Text t(bm::str(text, len), font_of(bm::str(font, fn), px, weight, italic != 0), spacing * px);
        // A long scrolling message can be wider than a texture. Draw it smaller and
        // report the size it stands for.
        const float widest = 16000.f, full = (float)t.w + px * 0.7f;
        if (full > widest && px > 7.f) {
            const float k = std::max(widest * 0.98f / full, 6.f / px);
            const int id = bm_text_texture(text, len, font, fn, px * k, weight, italic, spacing, w, h);
            if (id > 0) { *w = (int32_t)(*w / k); *h = (int32_t)(*h / k); }
            return id;
        }
        const double pad = std::ceil(px * 0.35); // room for the shader's outline and glow
        Canvas c((int)std::min(std::ceil(t.w) + pad * 2, 16384.), (int)std::min(std::ceil(t.h) + pad * 2, 4096.));
        if (!c.c) return bm::fail("could not draw the text");
        CGContextSetRGBFillColor(c.c, 1, 1, 1, 1);
        t.draw(c, pad, pad);
        *w = c.w; *h = c.h;
        return c.upload();
    }
}

int32_t bm_card_texture(const uint8_t *text, size_t len, float px, int32_t *w, int32_t *h) {
    @autoreleasepool {
        px = std::clamp(px, 8.f, 100.f);
        NSFont *plain = font_of("", px, 400, false), *bold = font_of("", px, 700, false);
        struct Cell { Text key, label; bool head = false; };
        struct Column { std::vector<Cell> rows; double key = 0, label = 0; };
        std::vector<Column> cols(1);
        const std::string all = bm::str(text, len);
        for (size_t at = 0; at <= all.size();) {
            const size_t end = std::min(all.find('\n', at), all.size());
            const std::string line = all.substr(at, end - at);
            at = end + 1;
            if (line == "---") { cols.emplace_back(); continue; }
            Column &c = cols.back();
            Cell cell;
            auto lay = [](const std::string &t, NSFont *f, double &widest) { Text l(t, f); widest = std::max(widest, l.w); return l; };
            const size_t tab = line.find('\t');
            double wide = 0;
            if (line.rfind("# ", 0) == 0) { cell.head = true; cell.key = lay(line.substr(2), bold, wide); }
            else if (tab != std::string::npos) { cell.key = lay(line.substr(0, tab), bold, c.key); cell.label = lay(line.substr(tab + 1), plain, c.label); }
            else cell.key = lay(line, plain, wide);
            c.label = std::max(c.label, wide - c.key - px * 0.8);
            c.rows.push_back(cell);
        }
        const double step = std::ceil(px * 1.55), pad = std::ceil(px * 1.2), gap = px * 0.8, between = px * 2.2;
        size_t rows = 0;
        double total = pad * 2 - between;
        for (auto &c : cols) { rows = std::max(rows, c.rows.size()); total += c.key + gap + c.label + between; }
        Canvas to((int)std::clamp(std::ceil(total), 16., 8192.), (int)std::clamp((double)rows * step + pad * 2, 16., 4096.));
        if (!to.c) return bm::fail("could not draw the card");
        CGPathRef round = CGPathCreateWithRoundedRect(CGRectMake(0, 0, to.w, to.h), px * 0.7, px * 0.7, nullptr);
        CGContextSetRGBFillColor(to.c, 0.07, 0.035, 0.05, 0.9);
        CGContextAddPath(to.c, round); CGContextFillPath(to.c);
        CGPathRelease(round);
        double x = pad;
        for (auto &c : cols) {
            double y = pad;
            for (auto &r : c.rows) {
                const bool pair = !r.label.empty();
                if (r.head) CGContextSetRGBFillColor(to.c, 1, 0.42, 0.4, 1); else if (pair) CGContextSetRGBFillColor(to.c, 1, 0.86, 0.78, 1); else CGContextSetRGBFillColor(to.c, 0.93, 0.88, 0.88, 1);
                r.key.draw(to, x, y);
                CGContextSetRGBFillColor(to.c, 0.93, 0.88, 0.88, 1);
                if (pair) r.label.draw(to, x + c.key + gap, y);
                y += step;
            }
            x += c.key + gap + c.label + between;
        }
        *w = to.w; *h = to.h;
        return to.upload();
    }
}

int32_t bm_image_texture(const uint8_t *path, size_t len, int32_t *w, int32_t *h) {
    @autoreleasepool {
        CGImageSourceRef s = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:@(bm::str(path, len).c_str())], nullptr);
        CGImageRef img = s ? CGImageSourceCreateImageAtIndex(s, 0, nullptr) : nullptr;
        if (s) CFRelease(s);
        if (!img) return bm::fail("could not open the picture");
        double iw = (double)CGImageGetWidth(img), ih = (double)CGImageGetHeight(img);
        const double k = std::min(1.0, 4096.0 / std::max(iw, ih));
        Canvas c(std::max(1, (int)(iw * k)), std::max(1, (int)(ih * k)));
        if (c.c) { CGContextSetInterpolationQuality(c.c, kCGInterpolationHigh); CGContextDrawImage(c.c, CGRectMake(0, 0, c.w, c.h), img); }
        CGImageRelease(img);
        if (!c.c) return bm::fail("could not convert the picture");
        *w = c.w; *h = c.h;
        return c.upload();
    }
}

void bm_look_up(void) {
    static struct Finder { std::thread t; ~Finder() { if (t.joinable()) t.join(); } } finder;
    if (finder.t.joinable()) finder.t.join();
    finder.t = std::thread([] {
        @autoreleasepool {
            std::string list = "0";
            NSArray *names = CFBridgingRelease(CTFontManagerCopyAvailableFontFamilyNames());
            for (NSString *n in [names sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)])
                if (![n hasPrefix:@"."] && list.size() + n.length * 3 < 200000) list += std::string("\n") + n.UTF8String;
            bm::post_event('F', list);
        }
    });
}
}
