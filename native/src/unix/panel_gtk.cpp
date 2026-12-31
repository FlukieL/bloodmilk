// The control panel on Linux: the same page as on Windows, in WebKitGTK.
#include "../internal.h"
#include <SDL3/SDL.h>
#include <gtk/gtk.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif
#include <webkit2/webkit2.h>
#include <algorithm>
#include <cmath>
#include "panel_page.h"

namespace {
bool g_ok, g_placed, g_open_max;
std::string g_title, g_ui;
GtkWidget *g_panel; WebKitWebView *g_web;
GdkRGBA g_back{0x14 / 255., 0x0b / 255., 0x0e / 255., 1};
double g_zoom = 1; bool g_top;
guint g_rest; // waits until the window has stopped moving

bool maximised() { return gtk_window_is_maximized(GTK_WINDOW(g_panel)); }
void report_place() {
    if (!g_panel || !gtk_widget_get_visible(g_panel)) return;
    static int x, y, w, h;
    if (!maximised()) { gtk_window_get_position(GTK_WINDOW(g_panel), &x, &y); gtk_window_get_size(GTK_WINDOW(g_panel), &w, &h); }
    if (w > 0) bm::post_event('W', std::to_string(x) + " " + std::to_string(y) + " " + std::to_string(w) + " " + std::to_string(h) + (maximised() ? " 1" : " 0"));
}
void close_panel() {
    report_place();
    gtk_widget_hide(g_panel);
    bm::post_event('P', "{\"cmd\":\"panel_closed\"}");
}
// The panel can change settings and files, so it may only ever show our own page.
gboolean decide(WebKitWebView *, WebKitPolicyDecision *d, WebKitPolicyDecisionType type, gpointer) {
    if (type == WEBKIT_POLICY_DECISION_TYPE_RESPONSE) return FALSE;
    WebKitNavigationAction *a = webkit_navigation_policy_decision_get_navigation_action(WEBKIT_NAVIGATION_POLICY_DECISION(d));
    char *home = g_filename_to_uri((g_ui + "/index.html").c_str(), nullptr, nullptr);
    const bool ours = type == WEBKIT_POLICY_DECISION_TYPE_NAVIGATION_ACTION && !g_strcmp0(webkit_uri_request_get_uri(webkit_navigation_action_get_request(a)), home);
    g_free(home);
    if (ours) return FALSE;
    webkit_policy_decision_ignore(d);
    return TRUE;
}
void create() {
    if (g_panel || !g_ok) return;
    g_panel = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_window_set_title(GTK_WINDOW(g_panel), g_title.c_str());
    GdkGeometry least{}; least.min_width = 560; least.min_height = 420;
    gtk_window_set_geometry_hints(GTK_WINDOW(g_panel), nullptr, &least, GDK_HINT_MIN_SIZE);
    g_signal_connect(g_panel, "delete-event", G_CALLBACK(+[](GtkWidget *, GdkEvent *, gpointer) -> gboolean { close_panel(); return TRUE; }), nullptr);
    g_signal_connect(g_panel, "destroy", G_CALLBACK(+[](GtkWidget *, gpointer) { g_panel = nullptr; g_web = nullptr; }), nullptr);
    g_signal_connect(g_panel, "configure-event", G_CALLBACK(+[](GtkWidget *, GdkEvent *, gpointer) -> gboolean {
        if (g_rest) g_source_remove(g_rest);
        g_rest = g_timeout_add(400, [](gpointer) -> gboolean { g_rest = 0; report_place(); return G_SOURCE_REMOVE; }, nullptr);
        return FALSE;
    }), nullptr);

    WebKitUserContentManager *m = webkit_user_content_manager_new();
    WebKitUserScript *script = webkit_user_script_new(BM_PANEL_SCRIPT, WEBKIT_USER_CONTENT_INJECT_TOP_FRAME, WEBKIT_USER_SCRIPT_INJECT_AT_DOCUMENT_START, nullptr, nullptr);
    WebKitUserStyleSheet *style = webkit_user_style_sheet_new(BM_PANEL_STYLE, WEBKIT_USER_CONTENT_INJECT_TOP_FRAME, WEBKIT_USER_STYLE_LEVEL_USER, nullptr, nullptr);
    webkit_user_content_manager_add_script(m, script); webkit_user_content_manager_add_style_sheet(m, style);
    webkit_user_script_unref(script); webkit_user_style_sheet_unref(style);
    g_signal_connect(m, "script-message-received::bloodmilk", G_CALLBACK(+[](WebKitUserContentManager *, WebKitJavascriptResult *r, gpointer) {
        JSCValue *v = webkit_javascript_result_get_js_value(r);
        if (!jsc_value_is_string(v)) return;
        char *s = jsc_value_to_string(v);
        bm::post_event('P', s);
        g_free(s);
    }), nullptr);
    webkit_user_content_manager_register_script_message_handler(m, "bloodmilk");
    WebKitWebContext *ctx = webkit_web_context_new_ephemeral(); // keeps nothing on disk
    g_web = WEBKIT_WEB_VIEW(g_object_new(WEBKIT_TYPE_WEB_VIEW, "web-context", ctx, "user-content-manager", m, nullptr));
    g_signal_connect(g_web, "decide-policy", G_CALLBACK(decide), nullptr);
    g_signal_connect(g_web, "context-menu", G_CALLBACK(+[](WebKitWebView *, gpointer, gpointer, gpointer, gpointer) -> gboolean { return TRUE; }), nullptr);
    webkit_web_view_set_background_color(g_web, &g_back);
    webkit_web_view_set_zoom_level(g_web, g_zoom);
    gtk_container_add(GTK_CONTAINER(g_panel), GTK_WIDGET(g_web));
    gtk_widget_show(GTK_WIDGET(g_web));
    if (!g_placed) bm_panel_place(0, 0, 0, 0, 0);
    gtk_window_set_keep_above(GTK_WINDOW(g_panel), g_top);
    char *uri = g_filename_to_uri((g_ui + "/index.html").c_str(), nullptr, nullptr);
    webkit_web_view_load_uri(g_web, uri);
    g_free(uri);
}
struct Place { int x, y, w, h; bool known; } g_want;
} // namespace

namespace bm {
void panel_pump() {
    if (!g_ok) return;
    // A busy page must not hold up the picture.
    for (const Uint64 end = SDL_GetTicksNS() + 6000000; g_main_context_iteration(nullptr, FALSE) && SDL_GetTicksNS() < end;) {}
}
} // namespace bm

extern "C" {
void bm_panel_start(const char *title, const char *ui_dir) {
    g_title = title; g_ui = ui_dir;
    // WebKit's faster drawing path leaves windows empty with NVIDIA's own driver.
    if (g_file_test("/proc/driver/nvidia/version", G_FILE_TEST_EXISTS)) g_setenv("WEBKIT_DISABLE_DMABUF_RENDERER", "1", FALSE);
    g_set_prgname("bloodmilk");
    g_ok = gtk_init_check(nullptr, nullptr);
}
void bm_panel_stop(void) {
    if (g_rest) g_source_remove(g_rest);
    g_rest = 0;
    if (g_panel) gtk_widget_destroy(g_panel);
    g_panel = nullptr; g_web = nullptr;
}
void bm_panel_show(int32_t on) {
    if (!on) { if (g_panel) gtk_widget_hide(g_panel); return; }
    if (!g_ok) { bm::post_event('B', "The control panel could not start."); return; }
    create();
    if (g_open_max) gtk_window_maximize(GTK_WINDOW(g_panel));
    g_open_max = false;
    gtk_window_set_keep_above(GTK_WINDOW(g_panel), g_top || bm::picture_full()); // or it would open behind the picture
    gtk_widget_show(g_panel);
    guint32 now = GDK_CURRENT_TIME;
#ifdef GDK_WINDOWING_X11
    // SDL had the click, so GTK has to ask when it is, or the desktop holds the window back.
    if (GDK_IS_X11_WINDOW(gtk_widget_get_window(g_panel))) now = gdk_x11_get_server_time(gtk_widget_get_window(g_panel));
#endif
    gtk_window_present_with_time(GTK_WINDOW(g_panel), now);
    if (g_want.known) gtk_window_move(GTK_WINDOW(g_panel), g_want.x, g_want.y);
    g_want.known = false;
}
void bm_panel_prepare(void) { create(); }
void bm_panel_drawn(void) {}
void bm_panel_place(int32_t x, int32_t y, int32_t w, int32_t h, int32_t maximized) {
    if (!g_ok) return;
    create();
    g_placed = true;
    GdkDisplay *d = gdk_display_get_default();
    GdkMonitor *m = w > 0 ? gdk_display_get_monitor_at_point(d, x + w / 2, y + h / 2) : gdk_display_get_primary_monitor(d);
    if (!m) m = gdk_display_get_monitor(d, 0);
    GdkRectangle k{0, 0, 1280, 720};
    if (m) gdk_monitor_get_workarea(m, &k);
    const bool known = w > 0;
    if (!known) { w = std::max(k.width * 7 / 10, 560); h = std::max(k.height * 7 / 10, 420); } // the first time: 70% of the screen
    w = std::min(w, k.width); h = std::min(h, k.height);
    x = known ? std::clamp(x, k.x - w + 160, k.x + k.width - 160) : k.x + (k.width - w) / 2;
    y = known ? std::clamp(y, k.y, k.y + k.height - 80) : k.y + (k.height - h) / 2;
    gtk_window_set_default_size(GTK_WINDOW(g_panel), w, h);
    gtk_window_resize(GTK_WINDOW(g_panel), w, h);
    gtk_window_move(GTK_WINDOW(g_panel), x, y);
    g_want = {x, y, w, h, true};
    g_open_max = maximized != 0;
}
void bm_panel_window(int32_t action) {
    if (!g_panel) return;
    if (action == 0) close_panel();
    else if (action == 1) gtk_window_iconify(GTK_WINDOW(g_panel));
    else if (maximised()) gtk_window_unmaximize(GTK_WINDOW(g_panel));
    else gtk_window_maximize(GTK_WINDOW(g_panel));
}
void bm_panel_view(int32_t percent, int32_t topmost) {
    g_zoom = percent / 100.0; g_top = topmost != 0;
    if (g_web) webkit_web_view_set_zoom_level(g_web, g_zoom);
    if (g_panel) gtk_window_set_keep_above(GTK_WINDOW(g_panel), g_top);
}
void bm_panel_frame(int32_t dark, int32_t, int32_t back) {
    if (!g_ok) return;
    g_back = {(back >> 16 & 255) / 255., (back >> 8 & 255) / 255., (back & 255) / 255., 1};
    g_object_set(gtk_settings_get_default(), "gtk-application-prefer-dark-theme", dark != 0, nullptr);
    if (g_web) webkit_web_view_set_background_color(g_web, &g_back);
}
void bm_panel_send(const uint8_t *json, size_t len) {
    if (!g_web) return;
    const std::string code = "window.bloodmilkReceive && bloodmilkReceive(" + bm::str(json, len) + ")";
    webkit_web_view_evaluate_javascript(g_web, code.c_str(), (gssize)code.size(), nullptr, nullptr, nullptr, nullptr, nullptr);
}
}
