// The control panel on macOS: the same page as on Windows, in WebKit. SDL runs the
// app's events, so everything here happens inside bm_host_poll.
#include "../internal.h"
#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#include <algorithm>
#include "panel_page.h"

@interface BloodmilkPanel : NSObject <NSWindowDelegate, WKScriptMessageHandler, WKNavigationDelegate>
@end

namespace {
NSString *g_title, *g_ui;
NSWindow *g_panel; WKWebView *g_web; BloodmilkPanel *g_self;
double g_zoom = 1; bool g_top, g_open_max, g_placed, g_dark = true;
NSColor *g_back;

NSURL *home() { return [NSURL fileURLWithPath:[g_ui stringByAppendingPathComponent:@"index.html"]]; }
double top_edge() { return NSMaxY(NSScreen.screens.firstObject.frame); } // macOS counts y upwards from here
void report_place() {
    if (!g_panel.visible || g_panel.miniaturized) return;
    static NSRect r;
    if (!g_panel.zoomed || r.size.width < 1) r = g_panel.frame;
    bm::post_event('W', std::to_string((int)r.origin.x) + " " + std::to_string((int)(top_edge() - NSMaxY(r))) + " " + std::to_string((int)r.size.width) + " " + std::to_string((int)r.size.height) + (g_panel.zoomed ? " 1" : " 0"));
}
void close_panel() {
    report_place();
    [g_panel orderOut:nil];
    bm::post_event('P', "{\"cmd\":\"panel_closed\"}");
}
void colours() {
    g_panel.appearance = [NSAppearance appearanceNamed:g_dark ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua];
    g_panel.backgroundColor = g_back; g_web.underPageBackgroundColor = g_back;
}
void create() {
    if (g_panel) return;
    g_self = [BloodmilkPanel new];
    g_panel = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1000, 700) styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
    g_panel.releasedWhenClosed = NO;
    g_panel.title = g_title;
    g_panel.minSize = NSMakeSize(560, 420);
    g_panel.delegate = g_self;
    g_panel.collectionBehavior = NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorMoveToActiveSpace; // so that it opens over a full screen picture
    g_panel.level = g_top ? NSFloatingWindowLevel : NSNormalWindowLevel;
    WKWebViewConfiguration *c = [WKWebViewConfiguration new];
    c.websiteDataStore = WKWebsiteDataStore.nonPersistentDataStore; // keeps nothing on disk
    [c.userContentController addScriptMessageHandler:g_self name:@"bloodmilk"];
    NSString *style = @"document.addEventListener('DOMContentLoaded', () => { const s = new CSSStyleSheet(); s.replaceSync('" BM_PANEL_STYLE "'); document.adoptedStyleSheets = [s]; });";
    [c.userContentController addUserScript:[[WKUserScript alloc] initWithSource:[@(BM_PANEL_SCRIPT) stringByAppendingString:style] injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]];
    g_web = [[WKWebView alloc] initWithFrame:g_panel.contentView.bounds configuration:c];
    g_web.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    g_web.navigationDelegate = g_self;
    g_web.pageZoom = g_zoom;
    [g_panel.contentView addSubview:g_web];
    colours();
    if (!g_placed) bm_panel_place(0, 0, 0, 0, 0);
    [g_web loadFileURL:home() allowingReadAccessToURL:[NSURL fileURLWithPath:g_ui isDirectory:YES]];
}
} // namespace

@implementation BloodmilkPanel
- (void)userContentController:(WKUserContentController *)c didReceiveScriptMessage:(WKScriptMessage *)m {
    if ([m.body isKindOfClass:NSString.class]) bm::post_event('P', ((NSString *)m.body).UTF8String);
}
// The panel can change settings and files, so it may only ever show our own page.
- (void)webView:(WKWebView *)w decidePolicyForNavigationAction:(WKNavigationAction *)a decisionHandler:(void (^)(WKNavigationActionPolicy))done {
    done(a.targetFrame.mainFrame && [a.request.URL.path isEqualToString:home().path] && a.request.URL.fileURL ? WKNavigationActionPolicyAllow : WKNavigationActionPolicyCancel);
}
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)w { [w reload]; }
- (BOOL)windowShouldClose:(NSWindow *)w { close_panel(); return NO; }
- (void)rest {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(rested) object:nil];
    [self performSelector:@selector(rested) withObject:nil afterDelay:0.4];
}
- (void)rested { report_place(); }
- (void)windowDidMove:(NSNotification *)n { [self rest]; }
- (void)windowDidResize:(NSNotification *)n { [self rest]; }
@end

namespace bm {
void panel_pump() {} // SDL has already handled the events of every window
} // namespace bm

extern "C" {
void bm_panel_start(const char *title, const char *ui_dir) {
    g_title = @(title); g_ui = @(ui_dir);
    g_back = [NSColor colorWithSRGBRed:0x14 / 255. green:0x0b / 255. blue:0x0e / 255. alpha:1];
}
void bm_panel_stop(void) {
    if (!g_panel) return;
    [NSObject cancelPreviousPerformRequestsWithTarget:g_self];
    [g_web.configuration.userContentController removeAllScriptMessageHandlers];
    g_panel.delegate = nil;
    [g_panel close];
    g_web = nil; g_panel = nil; g_self = nil;
}
void bm_panel_show(int32_t on) {
    @autoreleasepool {
        if (!on) { [g_panel orderOut:nil]; return; }
        create();
        if (g_open_max && !g_panel.zoomed) [g_panel zoom:nil];
        g_open_max = false;
        g_panel.level = g_top || bm::picture_full() ? NSFloatingWindowLevel : NSNormalWindowLevel;
        [g_panel makeKeyAndOrderFront:nil];
        [NSApp activateIgnoringOtherApps:YES];
    }
}
void bm_panel_prepare(void) { @autoreleasepool { create(); } }
void bm_panel_drawn(void) {}
void bm_panel_place(int32_t x, int32_t y, int32_t w, int32_t h, int32_t maximized) {
    @autoreleasepool {
        g_placed = true;
        create();
        const bool known = w > 0;
        NSScreen *on = NSScreen.mainScreen ?: NSScreen.screens.firstObject;
        const NSRect want = NSMakeRect(x, top_edge() - y - h, w, h);
        if (known) for (NSScreen *s in NSScreen.screens) if (NSIntersectsRect(s.visibleFrame, want)) { on = s; break; }
        const NSRect k = on.visibleFrame;
        // The first time: 70% of the screen.
        const double pw = std::min(known ? (double)w : std::max(k.size.width * .7, 560.), k.size.width), ph = std::min(known ? (double)h : std::max(k.size.height * .7, 420.), k.size.height);
        NSRect r = NSMakeRect(NSMidX(k) - pw / 2, NSMidY(k) - ph / 2, pw, ph);
        if (known) {
            r.origin.x = std::clamp(want.origin.x, k.origin.x - pw + 160, NSMaxX(k) - 160);
            r.origin.y = std::clamp(want.origin.y, k.origin.y + 80 - ph, NSMaxY(k) - ph);
        }
        [g_panel setFrame:r display:NO];
        g_open_max = maximized != 0;
    }
}
void bm_panel_window(int32_t action) {
    if (action == 0) close_panel(); else if (action == 1) [g_panel miniaturize:nil]; else [g_panel zoom:nil];
}
void bm_panel_view(int32_t percent, int32_t topmost) {
    g_zoom = percent / 100.0; g_top = topmost != 0;
    g_web.pageZoom = g_zoom;
    g_panel.level = g_top ? NSFloatingWindowLevel : NSNormalWindowLevel;
}
void bm_panel_frame(int32_t dark, int32_t, int32_t back) {
    @autoreleasepool {
        g_back = [NSColor colorWithSRGBRed:(back >> 16 & 255) / 255. green:(back >> 8 & 255) / 255. blue:(back & 255) / 255. alpha:1];
        g_dark = dark != 0;
        colours();
    }
}
void bm_panel_send(const uint8_t *json, size_t len) {
    if (!g_web) return;
    @autoreleasepool {
        NSString *data = [[NSString alloc] initWithBytes:json length:len encoding:NSUTF8StringEncoding];
        if (data) [g_web evaluateJavaScript:[NSString stringWithFormat:@"window.bloodmilkReceive && bloodmilkReceive(%@); 0", data] completionHandler:nil];
    }
}
}
