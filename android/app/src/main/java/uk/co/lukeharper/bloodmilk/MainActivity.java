package uk.co.lukeharper.bloodmilk;

import android.Manifest;
import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.res.AssetManager;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Insets;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.media.AudioAttributes;
import android.media.AudioFormat;
import android.media.AudioPlaybackCaptureConfiguration;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import android.media.projection.MediaProjectionConfig;
import android.media.projection.MediaProjectionManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.util.Log;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.webkit.JavascriptInterface;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;
import android.widget.RelativeLayout;
import android.widget.Toast;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.URL;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicInteger;
import javax.net.ssl.HttpsURLConnection;
import org.libsdl.app.SDLActivity;

/** The Android side of Bloodmilk. native/src/android/bridge.cpp calls the static methods. */
public class MainActivity extends SDLActivity {
    private static final String HOME = "https://panel.bloodmilk.example/";
    private static final int ASK_SOUND = 71, ASK_CAPTURE = 72, ASK_FILES = 73, ASK_SAVE = 74;
    private static MainActivity me;

    @Override protected String[] getLibraries() { return new String[] {"bloodmilk_native"}; }

    @Override protected void onCreate(Bundle state) {
        me = this;
        try { unpack(); } catch (IOException e) { Log.e("Bloodmilk", "The app's files could not be unpacked", e); }
        super.onCreate(state);
    }

    @Override protected void onDestroy() {
        if (web != null) { web.destroy(); web = null; frame = null; }
        controls = null;
        stopService(new Intent(this, CaptureService.class));
        super.onDestroy();
        if (me == this) me = null;
    }

    // ---- Files: Blood reads ordinary files, so they are unpacked once per version ----
    private void unpack() throws IOException {
        File to = new File(getFilesDir(), "app"), mark = new File(to, "unpacked");
        String now;
        try { now = String.valueOf(getPackageManager().getPackageInfo(getPackageName(), 0).lastUpdateTime); } catch (PackageManager.NameNotFoundException e) { now = ""; }
        if (mark.exists() && new String(Files.readAllBytes(mark.toPath()), StandardCharsets.UTF_8).equals(now)) return;
        remove(to);
        copy(getAssets(), "app", to);
        Files.write(mark.toPath(), now.getBytes(StandardCharsets.UTF_8));
    }
    private static void remove(File f) { File[] in = f.listFiles(); if (in != null) for (File x : in) remove(x); f.delete(); }
    private static void copy(AssetManager from, String path, File to) throws IOException {
        String[] in = from.list(path);
        if (in != null && in.length > 0) { to.mkdirs(); for (String x : in) copy(from, path + "/" + x, new File(to, x)); return; }
        try (InputStream i = from.open(path); OutputStream o = new FileOutputStream(to)) { pour(i, o, Integer.MAX_VALUE); }
    }
    private static void pour(InputStream i, OutputStream o, int most) throws IOException {
        byte[] b = new byte[65536];
        for (int n, all = 0; (n = i.read(b)) > 0; ) { if ((all += n) > most) throw new IOException("too long"); o.write(b, 0, n); }
    }
    private static String utf8(byte[] b) { return new String(b, StandardCharsets.UTF_8); }
    static byte[] libraryDir() { return me.getApplicationInfo().nativeLibraryDir.getBytes(StandardCharsets.UTF_8); }

    // ---- The control panel, over the picture ----
    private static WebView web;
    private static FrameLayout frame;
    private static ValueCallback<Uri[]> chosen;
    private static int colour = 0xff140b0e;
    private static native void panelSaid(byte[] json);

    /** The page talks to WebView2 on Windows. This gives it the same few names. */
    private static final String BRIDGE = "(() => { const heard = []; window.chrome = window.chrome || {};"
        + " Object.defineProperty(window.chrome, 'webview', { value: { postMessage: s => bloodmilkHost.post(s), postMessageWithAdditionalObjects: "
        + "async (what, files) => { for (const f of files) { const data = await new Promise(done => { const r = new FileReader(); r.onload = () => done(r.result); r.onerror = () => done(''); r.readAsDataURL(f); }); if (data) bloodmilkHost.post('\\u0001' + (/\\.\\w+$/.test(f.name) ? f.name : f.name + '.' + (f.type.split('/')[1] || 'png')) + '\\u0001' + data.slice(data.indexOf(',') + 1)); } },"
        + " addEventListener: (kind, f) => { if (kind === 'message') heard.push(f); } } });"
        + " window.bloodmilkReceive = data => { for (const f of heard) f({ data }); }; })();";
    private static final String STYLE = "\nbody { font-family: sans-serif; } [data-window=minimize], [data-window=maximize] { display: none; }";

    private static class Host {
        @JavascriptInterface public void post(String json) { panelSaid(json.getBytes(StandardCharsets.UTF_8)); }
        /** Asks again for whatever sound the user refused. Bloodmilk retries by itself, twice a second. */
        @JavascriptInterface public void askForSound() { captureRefused = false; askedCapture = false; askedSound = false; }
        /** Lets the user choose where a file of settings goes. */
        @JavascriptInterface public void save(String name, String text) {
            onScreen(() -> {
                me.saving = text;
                try { me.startActivityForResult(new Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("application/json").putExtra(Intent.EXTRA_TITLE, name), ASK_SAVE); }
                catch (RuntimeException e) { me.saving = null; Toast.makeText(me, "This phone has nowhere to save the file.", Toast.LENGTH_LONG).show(); }
            });
        }
    }
    private String saving;

    // ---- The touch controls ----
    private static Controls controls;
    private static String now = "";
    private float downX, downY;
    static void act(String json) { panelSaid(json.getBytes(StandardCharsets.UTF_8)); }

    /** A tap on the bare picture shows the controls or puts them away. Bloodmilk gets every touch as well. */
    @Override public boolean dispatchTouchEvent(MotionEvent e) {
        if (controls != null && (frame == null || frame.getVisibility() != View.VISIBLE)) {
            if (controls.holds(e.getX(), e.getY())) controls.wake();
            else if (e.getActionMasked() == MotionEvent.ACTION_DOWN) { downX = e.getX(); downY = e.getY(); }
            else if (e.getActionMasked() == MotionEvent.ACTION_UP && e.getEventTime() - e.getDownTime() < 350
                && Math.hypot(e.getX() - downX, e.getY() - downY) < ViewConfiguration.get(this).getScaledTouchSlop()) controls.toggle();
        }
        return super.dispatchTouchEvent(e);
    }
    private void told(String json) {
        now = json;
        if (controls == null) {
            controls = new Controls(this);
            RelativeLayout.LayoutParams at = new RelativeLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
            at.addRule(RelativeLayout.ALIGN_PARENT_BOTTOM);
            mLayout.addView(controls, frame == null ? -1 : mLayout.indexOfChild(frame), at); // under the settings
            controls.requestApplyInsets();
            controls.wake();
        }
        controls.tell(now);
    }

    private void create() {
        if (web != null) return;
        web = new WebView(this);
        web.getSettings().setJavaScriptEnabled(true); // our own page, and nothing else can load
        web.getSettings().setAllowFileAccess(false);
        web.getSettings().setAllowContentAccess(false);
        web.getSettings().setUseWideViewPort(false); // as wide as the phone is, so the page picks its narrow or wide layout
        web.setBackgroundColor(colour);
        web.addJavascriptInterface(new Host(), "bloodmilkHost");
        web.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) { return true; }
            @Override public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest r) {
                String url = r.getUrl().toString();
                try {
                    if (!url.startsWith(HOME) || url.contains("..")) throw new IOException("not ours");
                    String name = r.getUrl().getPath().substring(1);
                    if (name.equals("bridge.js")) return new WebResourceResponse("text/javascript", "utf-8", new ByteArrayInputStream(BRIDGE.getBytes(StandardCharsets.UTF_8)));
                    ByteArrayOutputStream b = new ByteArrayOutputStream();
                    try (InputStream i = getAssets().open("app/assets/ui/" + name)) { pour(i, b, Integer.MAX_VALUE); }
                    byte[] data = b.toByteArray();
                    if (name.equals("index.html")) data = utf8(data).replace("<script src=\"panel.js\">", "<script src=\"bridge.js\"></script><script src=\"panel.js\">").getBytes(StandardCharsets.UTF_8);
                    if (name.equals("style.css")) data = (utf8(data) + STYLE).getBytes(StandardCharsets.UTF_8);
                    String kind = name.endsWith(".html") ? "text/html" : name.endsWith(".css") ? "text/css" : name.endsWith(".js") ? "text/javascript" : "image/jpeg";
                    return new WebResourceResponse(kind, kind.startsWith("text") ? "utf-8" : null, new ByteArrayInputStream(data));
                } catch (IOException e) {
                    return new WebResourceResponse("text/plain", "utf-8", 404, "Not found", null, new ByteArrayInputStream(new byte[0]));
                }
            }
        });
        web.setWebChromeClient(new WebChromeClient() {
            @Override public boolean onShowFileChooser(WebView v, ValueCallback<Uri[]> answer, FileChooserParams p) {
                if (chosen != null) chosen.onReceiveValue(null);
                chosen = answer;
                boolean settings = String.join(",", p.getAcceptTypes()).contains("json"); // Android has no kind of file for them that every app knows
                Intent i = new Intent(Intent.ACTION_GET_CONTENT).addCategory(Intent.CATEGORY_OPENABLE).setType(settings ? "*/*" : "image/*").putExtra(Intent.EXTRA_ALLOW_MULTIPLE, p.getMode() == FileChooserParams.MODE_OPEN_MULTIPLE);
                try { startActivityForResult(i, ASK_FILES); } catch (RuntimeException e) { chosen = null; return false; }
                return true;
            }
        });
        frame = new FrameLayout(this);
        frame.setBackgroundColor(colour);
        frame.setOnApplyWindowInsetsListener((v, in) -> { // stay clear of the camera, the system's bars and the keyboard
            Insets i = in.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
            v.setPadding(i.left, i.top, i.right, i.bottom);
            return WindowInsets.CONSUMED;
        });
        frame.addView(web);
        frame.setVisibility(View.GONE);
        mLayout.addView(frame, new ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        web.loadUrl(HOME + "index.html");
    }
    private static void onScreen(Runnable r) { MainActivity a = me; if (a != null) a.runOnUiThread(() -> { if (me == a) r.run(); }); }
    static void panelPrepare() { onScreen(() -> me.create()); }
    static void panelShow(int on) { onScreen(() -> { me.create(); frame.setVisibility(on != 0 ? View.VISIBLE : View.GONE); if (on != 0) { frame.requestApplyInsets(); web.requestFocus(); } else if (me.controls != null) me.controls.wake(); }); }
    static void panelColour(int c) { colour = c; onScreen(() -> { if (web != null) { web.setBackgroundColor(c); frame.setBackgroundColor(c); } }); }
    static void panelSend(byte[] json) { String s = utf8(json); if (s.startsWith("{\"t\":\"now\"")) { onScreen(() -> me.told(s)); return; } onScreen(() -> { if (web != null) web.evaluateJavascript("window.bloodmilkReceive && bloodmilkReceive(" + s + "); 0", null); }); }

    @Override public void onBackPressed() {
        if (web != null && frame.getVisibility() == View.VISIBLE) {
            frame.setVisibility(View.GONE);
            if (controls != null) controls.wake();
            panelSaid("{\"cmd\":\"panel_closed\"}".getBytes(StandardCharsets.UTF_8));
        } else super.onBackPressed();
    }

    // ---- Text and pictures: width, height, then premultiplied RGBA ----
    private static byte[] pixels(Bitmap b) {
        ByteBuffer out = ByteBuffer.allocate(8 + b.getByteCount()).order(ByteOrder.LITTLE_ENDIAN);
        out.putInt(b.getWidth()).putInt(b.getHeight());
        b.copyPixelsToBuffer(out);
        b.recycle();
        return out.array();
    }
    private static Paint paint(String font, float px, int weight, boolean italic) {
        Paint p = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.SUBPIXEL_TEXT_FLAG);
        String family = font.isEmpty() || font.equals("Segoe UI") ? "sans-serif" : font; // Segoe UI is the default in the settings
        p.setTypeface(Typeface.create(Typeface.create(family, Typeface.NORMAL), Math.max(1, Math.min(1000, weight)), italic));
        p.setTextSize(px);
        p.setColor(Color.WHITE);
        return p;
    }
    static byte[] text(byte[] text, byte[] font, float px, int weight, int italic, float spacing) {
        px = Math.max(6, Math.min(px, 1000));
        Paint p = paint(utf8(font), px, weight, italic != 0);
        p.setLetterSpacing(spacing);
        String[] lines = utf8(text).split("\n", -1);
        float wide = 1;
        for (String l : lines) wide = Math.max(wide, p.measureText(l));
        Paint.FontMetrics m = p.getFontMetrics();
        float step = (float) Math.ceil(m.descent - m.ascent + m.leading), pad = (float) Math.ceil(px * .35f); // room for the shader's outline and glow
        // A long scrolling message can be wider than a texture. Draw it smaller and report the size it stands for.
        float full = wide + pad * 2, k = full > 8000 ? 8000 / full : 1;
        Bitmap b = Bitmap.createBitmap((int) Math.ceil(full * k), (int) Math.max(1, Math.min(4096, Math.ceil((step * lines.length + pad * 2) * k))), Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(b);
        c.scale(k, k);
        for (int i = 0; i < lines.length; i++) c.drawText(lines[i], pad + (wide - p.measureText(lines[i])) / 2, pad + step * i - m.ascent, p);
        return pixels(b);
    }
    static byte[] card(byte[] text, float px) {
        px = Math.max(8, Math.min(px, 100));
        Paint plain = paint("", px, 400, false), bold = paint("", px, 700, false);
        List<List<String>> cols = new ArrayList<>();
        cols.add(new ArrayList<>());
        for (String l : utf8(text).split("\n", -1)) if (l.equals("---")) cols.add(new ArrayList<>()); else cols.get(cols.size() - 1).add(l);
        float step = (float) Math.ceil(px * 1.55f), pad = (float) Math.ceil(px * 1.2f), gap = px * .8f, between = px * 2.2f, total = pad * 2 - between;
        int rows = 0;
        float[] keys = new float[cols.size()], labels = new float[cols.size()];
        for (int i = 0; i < keys.length; i++) {
            float wide = 0;
            for (String l : cols.get(i)) {
                int tab = l.indexOf('\t');
                if (l.startsWith("# ")) wide = Math.max(wide, bold.measureText(l.substring(2)));
                else if (tab >= 0) { keys[i] = Math.max(keys[i], bold.measureText(l.substring(0, tab))); labels[i] = Math.max(labels[i], plain.measureText(l.substring(tab + 1))); }
                else wide = Math.max(wide, plain.measureText(l));
            }
            labels[i] = Math.max(labels[i], wide - keys[i] - gap);
            rows = Math.max(rows, cols.get(i).size());
            total += keys[i] + gap + labels[i] + between;
        }
        Bitmap b = Bitmap.createBitmap((int) Math.max(16, Math.min(8192, Math.ceil(total))), (int) Math.max(16, Math.min(4096, rows * step + pad * 2)), Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(b);
        Paint back = new Paint(Paint.ANTI_ALIAS_FLAG);
        back.setColor(Color.argb(.9f, .07f, .035f, .05f));
        c.drawRoundRect(0, 0, b.getWidth(), b.getHeight(), px * .7f, px * .7f, back);
        float x = pad, up = -plain.getFontMetrics().ascent;
        int words = Color.rgb(.93f, .88f, .88f);
        plain.setColor(words);
        for (int i = 0; i < keys.length; i++) {
            float y = pad + up;
            for (String l : cols.get(i)) {
                int tab = l.indexOf('\t');
                if (l.startsWith("# ")) { bold.setColor(Color.rgb(1f, .42f, .4f)); c.drawText(l.substring(2), x, y, bold); }
                else if (tab >= 0) { bold.setColor(Color.rgb(1f, .86f, .78f)); c.drawText(l.substring(0, tab), x, y, bold); c.drawText(l.substring(tab + 1), x + keys[i] + gap, y, plain); }
                else c.drawText(l, x, y, plain);
                y += step;
            }
            x += keys[i] + gap + labels[i] + between;
        }
        return pixels(b);
    }
    static byte[] image(byte[] path) {
        BitmapFactory.Options o = new BitmapFactory.Options();
        o.inJustDecodeBounds = true;
        BitmapFactory.decodeFile(utf8(path), o);
        o.inSampleSize = 1;
        while (Math.max(o.outWidth, o.outHeight) / o.inSampleSize > 4096) o.inSampleSize *= 2;
        o.inJustDecodeBounds = false;
        o.inPreferredConfig = Bitmap.Config.ARGB_8888;
        Bitmap b = BitmapFactory.decodeFile(utf8(path), o);
        return b == null ? null : pixels(b);
    }
    static byte[] jpeg(int w, int h, byte[] bgra) {
        int[] px = new int[w * h];
        ByteBuffer.wrap(bgra).order(ByteOrder.LITTLE_ENDIAN).asIntBuffer().get(px);
        for (int i = 0; i < px.length; i++) px[i] |= 0xff000000;
        ByteArrayOutputStream o = new ByteArrayOutputStream();
        Bitmap b = Bitmap.createBitmap(px, w, h, Bitmap.Config.ARGB_8888);
        boolean ok = b.compress(Bitmap.CompressFormat.JPEG, 80, o);
        b.recycle();
        return ok ? o.toByteArray() : null;
    }
    static int savePng(byte[] path, int w, int h, byte[] bgra) throws IOException {
        int[] px = new int[w * h];
        ByteBuffer.wrap(bgra).order(ByteOrder.LITTLE_ENDIAN).asIntBuffer().get(px);
        for (int i = 0; i < px.length; i++) px[i] |= 0xff000000;
        try (OutputStream o = new FileOutputStream(utf8(path))) { return Bitmap.createBitmap(px, w, h, Bitmap.Config.ARGB_8888).compress(Bitmap.CompressFormat.PNG, 100, o) ? 1 : 0; }
    }

    // ---- Sound: what other apps play, which they may refuse, or the microphone ----
    private static final ConcurrentHashMap<Integer, AudioRecord> sounds = new ConcurrentHashMap<>();
    private static final AtomicInteger nextSound = new AtomicInteger();
    private static volatile boolean askedSound, askedCapture, captureRefused;
    private static final java.util.Set<Integer> standIns = ConcurrentHashMap.newKeySet(); // microphones used because the other sound was refused

    /** Returns a number to read from, or -1 while the user has not agreed yet. Bloodmilk tries again by itself. */
    static int soundOpen(int kind) {
        MainActivity a = me;
        if (a == null) return -1;
        if (a.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            if (!askedSound) { askedSound = true; onScreen(() -> a.requestPermissions(new String[] {Manifest.permission.RECORD_AUDIO}, ASK_SOUND)); }
            return -1;
        }
        boolean played = kind == 0 && !captureRefused;
        if (played && CaptureService.projection == null) {
            if (!askedCapture) { askedCapture = true; onScreen(() -> a.startActivityForResult(a.sharing(), ASK_CAPTURE)); }
            return -1;
        }
        AudioFormat f = new AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_FLOAT).setSampleRate(48000).setChannelMask(played ? AudioFormat.CHANNEL_IN_STEREO : AudioFormat.CHANNEL_IN_MONO).build();
        AudioRecord.Builder b = new AudioRecord.Builder().setAudioFormat(f).setBufferSizeInBytes(48000);
        try {
            if (played) b.setAudioPlaybackCaptureConfig(new AudioPlaybackCaptureConfiguration.Builder(CaptureService.projection)
                .addMatchingUsage(AudioAttributes.USAGE_MEDIA).addMatchingUsage(AudioAttributes.USAGE_GAME).addMatchingUsage(AudioAttributes.USAGE_UNKNOWN).build());
            else b.setAudioSource(MediaRecorder.AudioSource.UNPROCESSED);
            AudioRecord r = b.build();
            r.startRecording();
            int id = nextSound.incrementAndGet();
            sounds.put(id, r);
            if (kind == 0 && !played) standIns.add(id);
            return id;
        } catch (RuntimeException e) {
            Log.w("Bloodmilk", "No sound", e);
            return -1;
        }
    }
    private Intent sharing() {
        MediaProjectionManager m = getSystemService(MediaProjectionManager.class);
        // One app alone would leave the sound of the others out, so newer Androids are told not to offer that.
        return Build.VERSION.SDK_INT >= 34 ? m.createScreenCaptureIntent(MediaProjectionConfig.createConfigForDefaultDisplay()) : m.createScreenCaptureIntent();
    }
    /** The next 480 stereo frames, as floats. */
    static byte[] soundRead(int id) {
        AudioRecord r = sounds.get(id);
        if (r == null || !captureRefused && standIns.contains(id)) return null; // ask again
        int channels = r.getChannelCount();
        float[] in = new float[480 * channels];
        if (r.read(in, 0, in.length, AudioRecord.READ_BLOCKING) != in.length) return null;
        ByteBuffer out = ByteBuffer.allocate(480 * 8).order(ByteOrder.nativeOrder());
        for (int i = 0; i < 480; i++) { out.putFloat(in[i * channels]); out.putFloat(in[i * channels + channels - 1]); }
        return out.array();
    }
    static void soundClose(int id) { standIns.remove(id); AudioRecord r = sounds.remove(id); if (r != null) r.release(); }

    @Override protected void onActivityResult(int request, int result, Intent data) {
        super.onActivityResult(request, result, data);
        if (request == ASK_SAVE) {
            String text = saving;
            saving = null;
            if (text == null || result != Activity.RESULT_OK || data == null || data.getData() == null) return;
            String said = "Settings exported.";
            try (OutputStream o = getContentResolver().openOutputStream(data.getData(), "wt")) { o.write(text.getBytes(StandardCharsets.UTF_8)); }
            catch (IOException | RuntimeException e) { said = "The settings could not be exported."; }
            Toast.makeText(this, said, Toast.LENGTH_LONG).show();
            return;
        }
        if (request == ASK_FILES && chosen != null) {
            Uri[] got = null;
            if (result == Activity.RESULT_OK && data != null) {
                if (data.getClipData() != null) {
                    got = new Uri[data.getClipData().getItemCount()];
                    for (int i = 0; i < got.length; i++) got[i] = data.getClipData().getItemAt(i).getUri();
                } else if (data.getData() != null) got = new Uri[] {data.getData()};
            }
            chosen.onReceiveValue(got);
            chosen = null;
        }
        if (request != ASK_CAPTURE) return;
        if (result != Activity.RESULT_OK || data == null) { // the microphone then
            captureRefused = true;
            Toast.makeText(this, "Bloodmilk listens through the microphone instead.", Toast.LENGTH_LONG).show();
            return;
        }
        startForegroundService(new Intent(this, CaptureService.class).putExtra("data", data));
    }

    // ---- The web ----
    static int open(byte[] url) {
        MainActivity a = me;
        if (a == null || !utf8(url).startsWith("https://")) return 0;
        try { a.startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(utf8(url)))); return 1; } catch (RuntimeException e) { return 0; }
    }
    /** The HTTP status in four bytes, then the answer. */
    static byte[] fetch(byte[] url) throws IOException {
        HttpsURLConnection c = (HttpsURLConnection) new URL(utf8(url)).openConnection(); // never follows a redirect to http
        c.setConnectTimeout(10000); c.setReadTimeout(30000);
        c.setRequestProperty("User-Agent", "Bloodmilk");
        try {
            int status = c.getResponseCode();
            ByteArrayOutputStream b = new ByteArrayOutputStream();
            b.write(ByteBuffer.allocate(4).order(ByteOrder.LITTLE_ENDIAN).putInt(status).array());
            if (status == 200) try (InputStream i = c.getInputStream()) { pour(i, b, 900000); }
            return b.toByteArray();
        } finally { c.disconnect(); }
    }
}
