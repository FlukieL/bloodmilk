// Bloodmilk native layer: GPU, window, browser, text, network. Plain C ABI for
// Blood. Slices are (pointer, size_t); text is UTF-8 and not NUL-terminated.
// Unless noted, call these from the app's main thread. Failures return a
// negative number and bm_last_error explains the latest one.
#pragma once
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

int32_t bm_last_error(uint8_t *out, size_t cap); // returns length

// ---- GPU (gpu_vulkan.cpp) --------------------------------------------------
enum { BM_FMT_SWAPCHAIN = 0, BM_FMT_RGBA16F = 1, BM_FMT_RGBA8 = 2, BM_FMT_R32F = 3, BM_FMT_BGRA8 = 4 };
enum { BM_BLEND_NONE = 0, BM_BLEND_PREMUL = 1, BM_BLEND_ADD = 2 };
enum { BM_VSYNC_OFF = 0, BM_VSYNC_ON = 1 };
#define BM_MAX_TEXTURES 8

// Needs the window from bm_host_start. adapter picks a GPU by name substring,
// empty for the best one. nvidia != 0 asks for NVIDIA Reflex when supported.
int32_t bm_gpu_init(const uint8_t *adapter, size_t adapter_len, int32_t vsync, int32_t nvidia);
void bm_gpu_shutdown(void);
int32_t bm_gpu_name(uint8_t *out, size_t cap);
int32_t bm_gpu_adapters(uint8_t *out, size_t cap); // newline separated
int32_t bm_gpu_set_vsync(int32_t vsync);
// Returns 1 when Reflex is active, 0 when it is off or unsupported.
int32_t bm_gpu_set_reflex(int32_t on, uint32_t min_interval_us);
// The frame limit set in NVIDIA's control panel for this program, 0 = none. Only reads.
int32_t bm_driver_limit(void);
float bm_gpu_ms(void); // GPU time of the latest finished frame

int32_t bm_tex_target(int32_t w, int32_t h, int32_t fmt); // render target
int32_t bm_tex_data(int32_t w, int32_t h, int32_t fmt);   // upload only
void bm_tex_free(int32_t id);
// Uploads are only valid between begin and end.
int32_t bm_tex_upload(int32_t id, const uint8_t *data, size_t len);
int32_t bm_tex_upload_f32(int32_t id, const float *data, size_t count);

// Returns at once and prepares the pipeline on other threads. A pass that needs it
// sooner waits for it.
int32_t bm_pipe_create(const uint8_t *vert, size_t vert_len, const uint8_t *frag, size_t frag_len,
                       int32_t fmt, int32_t blend);
int32_t bm_pipe_wait(int32_t id); // 0 = usable, -1 = failed
void bm_pipe_free(int32_t id);

// 1 = drawing, 0 = nothing to draw to (minimised), <0 = device failure.
int32_t bm_frame_begin(int32_t *w, int32_t *h);
// target 0 is the window. rect is in target pixels. clear != 0 clears first.
int32_t bm_pass(int32_t target, int32_t pipe, const int32_t *tex, size_t tex_count,
                const float *uniforms, size_t uniform_count,
                float x, float y, float w, float h, int32_t clear);
int32_t bm_frame_end(void);
// Saves the frame in progress as PNG when bm_frame_end runs.
int32_t bm_gpu_capture(const uint8_t *path, size_t len);
// Sends the frame in progress to the control panel as {"t":"preview","jpg":"<base64>"},
// made this small. It arrives a frame or two later and never holds the picture up.
int32_t bm_gpu_preview(int32_t w, int32_t h);

// ---- Window and events (host_win32.cpp) ------------------------------------
int32_t bm_host_start(const uint8_t *title, size_t title_len, const uint8_t *data_dir, size_t data_len,
                      const uint8_t *ui_dir, size_t ui_len, int32_t w, int32_t h);
void bm_host_stop(void);
// Copies the next event and returns its length, 0 when there is none. The first
// byte is the kind: K key, R key repeat, P panel JSON, D path of a file dropped on
// either window or chosen in the panel, B browser note,
// H network result, Q quit.
int32_t bm_host_poll(uint8_t *out, size_t cap);
void bm_host_fullscreen(int32_t on, int32_t monitor); // monitor -1 = current
void bm_host_topmost(int32_t on);
void bm_host_title(const uint8_t *text, size_t len); // of the picture window
int32_t bm_host_monitors(void);
int32_t bm_host_refresh(void); // of the display the window is on, in thousandths of a Hz
void bm_panel_show(int32_t on);
void bm_panel_prepare(void); // loads the page while the window is still hidden
void bm_panel_drawn(void); // the page is complete, so it replaces the launch animation
// Where the controls open, in screen pixels. width 0 = centred, 70% of the screen.
// Moves come back from bm_host_poll as 'W' and "x y width height maximized".
void bm_panel_place(int32_t x, int32_t y, int32_t w, int32_t h, int32_t maximized);
void bm_panel_window(int32_t action); // 0 close, 1 minimize, 2 maximize or restore
void bm_panel_view(int32_t percent, int32_t topmost); // size of everything in it, and staying on top
void bm_panel_frame(int32_t dark, int32_t bar, int32_t back); // 0xRRGGBB, for the parts Windows draws
void bm_panel_send(const uint8_t *json, size_t len);

// ---- Browser overlays (browser_webview2.cpp) -------------------------------
#define BM_BROWSERS 8
int32_t bm_browser_open(int32_t slot, const uint8_t *url, size_t len, int32_t w, int32_t h,
                        int32_t fps, int32_t muted);
void bm_browser_close(int32_t slot);
// Uploads the newest frame. Returns the texture id, or 0 before the first one.
int32_t bm_browser_texture(int32_t slot);

// ---- Text and images (text_image.cpp) --------------------------------------
// Both return a texture id. Call between begin and end.
int32_t bm_text_texture(const uint8_t *text, size_t len, const uint8_t *font, size_t font_len,
                        float px, int32_t weight, int32_t italic, float spacing, int32_t *w, int32_t *h);
void bm_look_up(void); // in the background, answered by 'F' with bm_driver_limit and the installed font families, one a line
// A dark card with a table on it. Lines are "key\tlabel", "# heading" or plain
// text, and a line "---" starts the next column.
int32_t bm_card_texture(const uint8_t *text, size_t len, float px, int32_t *w, int32_t *h);
int32_t bm_image_texture(const uint8_t *path, size_t len, int32_t *w, int32_t *h);

// ---- System (system_win32.cpp) ---------------------------------------------
// out: year, month, day, hour, minute, second, millisecond, weekday (Sunday 0)
void bm_local_time(int32_t *out, size_t cap);
int32_t bm_exe_dir(uint8_t *out, size_t cap);
int32_t bm_appdata_dir(uint8_t *out, size_t cap);
// Runs a program without a console window and waits. Returns its exit code.
int32_t bm_run(const uint8_t *cmd, size_t len, uint8_t *out, size_t cap, int32_t *out_len);
int32_t bm_launch(const uint8_t *cmd, size_t len); // does not wait
int32_t bm_open_folder(const uint8_t *path, size_t len);
int32_t bm_open_web(const uint8_t *url, size_t len); // https only, in the default browser
// https only. Empty path returns the body in an H event, otherwise the file is
// saved. Event text: H<id>\n<status>\n<sha256>\n<body>
int32_t bm_fetch(int32_t id, const uint8_t *url, size_t url_len, const uint8_t *path, size_t path_len);
// Replaces files in dst with those in src, renaming ones in use to *.bm-old.
int32_t bm_swap_files(const uint8_t *src, size_t src_len, const uint8_t *dst, size_t dst_len);
void bm_clean_old(const uint8_t *dir, size_t len);

#ifdef __cplusplus
}
#endif
