package uk.co.lukeharper.bloodmilk;

import android.content.Context;
import android.content.res.ColorStateList;
import android.content.res.Configuration;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Insets;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.RippleDrawable;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.View;
import android.view.WindowInsets;
import android.view.accessibility.AccessibilityManager;
import android.widget.LinearLayout;
import android.widget.TextView;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/** The buttons at the bottom of the picture, like the ones on the website. They fade out by themselves. */
class Controls extends LinearLayout {
    private static final int CREAM = 0xfffbeee8;
    private final TextView name;
    private final LinearLayout row;
    private final Button play, colours;
    private final Runnable sleep = this::sleep;
    private boolean awake;

    Controls(Context c) {
        super(c);
        setBackground(new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, new int[] {0x00140b0e, 0xd1140b0e}));
        setAlpha(0);
        setVisibility(INVISIBLE);
        name = new TextView(c);
        name.setTextColor(CREAM);
        name.setTextSize(17);
        name.setTypeface(Typeface.create(Typeface.DEFAULT, 600, false));
        name.setMaxLines(2);
        name.setEllipsize(TextUtils.TruncateAt.END);
        name.setShadowLayer(dp(3), 0, dp(1), 0xaa000000);
        row = new LinearLayout(c);
        addView(name);
        addView(row);
        add("Previous scene", 0, "{\"cmd\":\"prev\"}");
        play = add("Change scenes automatically", 1, "{\"cmd\":\"do\",\"id\":\"auto\"}");
        add("Next scene", 3, "{\"cmd\":\"next\"}");
        colours = add("Next colour scheme", 4, "{\"cmd\":\"do\",\"id\":\"theme_next\"}");
        add("Settings", 5, "{\"cmd\":\"do\",\"id\":\"panel\"}");
        arrange(getResources().getConfiguration());
        room(Insets.NONE);
        setOnApplyWindowInsetsListener((v, in) -> { room(in.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout())); return in; });
    }
    private int dp(float n) { return Math.round(n * getResources().getDisplayMetrics().density); }
    private void room(Insets i) { setPadding(i.left + dp(14), dp(44), i.right + dp(14), i.bottom + dp(14)); }
    /** Side by side, or the name above the buttons on a folded phone. */
    private void arrange(Configuration c) {
        boolean narrow = c.screenWidthDp < 480;
        setOrientation(narrow ? VERTICAL : HORIZONTAL);
        setGravity(narrow ? Gravity.CENTER_HORIZONTAL : Gravity.CENTER_VERTICAL);
        LayoutParams p = narrow ? new LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT) : new LayoutParams(0, LayoutParams.WRAP_CONTENT, 1);
        p.setMargins(0, 0, narrow ? 0 : dp(8), narrow ? dp(12) : 0);
        name.setLayoutParams(p);
    }
    @Override protected void onConfigurationChanged(Configuration c) { super.onConfigurationChanged(c); arrange(c); }
    private Button add(String says, int icon, String json) {
        Button b = new Button(getContext(), icon);
        b.setContentDescription(says);
        b.setOnClickListener(v -> MainActivity.act(json));
        LayoutParams p = new LayoutParams(dp(50), dp(50));
        p.setMarginStart(dp(6));
        row.addView(b, p);
        return b;
    }

    /** What is on, as bloodmilk.panel.Now writes it. */
    void tell(String json) {
        try {
            JSONObject o = new JSONObject(json);
            name.setText(o.getString("scene"));
            boolean auto = o.getBoolean("auto");
            play.draw(auto ? 2 : 1);
            play.setContentDescription(auto ? "Stay on this scene" : "Change scenes automatically");
            JSONArray a = o.getJSONArray("colors");
            int[] c = new int[a.length()];
            for (int i = 0; i < c.length; i++) c[i] = Color.parseColor(a.getString(i));
            colours.fill(c);
        } catch (JSONException | IllegalArgumentException e) { android.util.Log.w("Bloodmilk", "The controls were told something unreadable", e); }
    }

    // ---- Coming and going ----
    boolean holds(float x, float y) {
        int[] at = new int[2];
        getLocationInWindow(at);
        return awake && y >= at[1] + dp(30) && y < at[1] + getHeight() && x >= at[0] && x < at[0] + getWidth();
    }
    void toggle() { if (awake) sleep(); else wake(); }
    void wake() {
        removeCallbacks(sleep);
        AccessibilityManager m = getContext().getSystemService(AccessibilityManager.class);
        if (!m.isTouchExplorationEnabled()) // a screen reader cannot find what has faded
            postDelayed(sleep, m.getRecommendedTimeoutMillis(3500, AccessibilityManager.FLAG_CONTENT_CONTROLS | AccessibilityManager.FLAG_CONTENT_ICONS));
        if (awake) return;
        awake = true;
        setVisibility(VISIBLE);
        animate().alpha(1).setDuration(200).withEndAction(null);
    }
    private void sleep() {
        removeCallbacks(sleep);
        awake = false;
        animate().alpha(0).setDuration(450).withEndAction(() -> setVisibility(INVISIBLE));
    }

    /** A round button with one of the app's own line drawings, on a square of 20. */
    private static class Button extends View {
        private final Paint line = new Paint(Paint.ANTI_ALIAS_FLAG), body = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Path path = new Path();
        private int icon;
        private int[] ink;

        Button(Context c, int icon) {
            super(c);
            line.setStyle(Paint.Style.STROKE); line.setStrokeWidth(1.7f); line.setStrokeCap(Paint.Cap.ROUND); line.setStrokeJoin(Paint.Join.ROUND); line.setColor(CREAM);
            body.setColor(CREAM);
            setClickable(true); setFocusable(true);
            GradientDrawable disc = new GradientDrawable();
            disc.setShape(GradientDrawable.OVAL); disc.setColor(0xb820131a); disc.setStroke(Math.max(1, Math.round(c.getResources().getDisplayMetrics().density)), 0xff45303a);
            setBackground(new RippleDrawable(ColorStateList.valueOf(0x66ff6b5e), disc, null));
            draw(icon);
        }
        @Override public CharSequence getAccessibilityClassName() { return "android.widget.Button"; }
        void fill(int[] c) { ink = c; invalidate(); }
        void draw(int which) {
            icon = which;
            path.reset();
            switch (which) {
                case 0: path.moveTo(12.5f, 4.5f); path.lineTo(7, 10); path.lineTo(12.5f, 15.5f); break;
                case 1: path.moveTo(6, 4); path.lineTo(16, 10); path.lineTo(6, 16); path.close(); break;
                case 2: path.addRect(5, 4, 8, 16, Path.Direction.CW); path.addRect(12, 4, 15, 16, Path.Direction.CW); break;
                case 3: path.moveTo(7.5f, 4.5f); path.lineTo(13, 10); path.lineTo(7.5f, 15.5f); break;
                case 4: path.moveTo(10, 2.5f); path.cubicTo(12, 6, 15.5f, 8.5f, 15.5f, 12); path.cubicTo(15.5f, 19.3f, 4.5f, 19.3f, 4.5f, 12); path.cubicTo(4.5f, 8.5f, 8, 6, 10, 2.5f); path.close(); break;
                default:
                    path.moveTo(3, 6); path.lineTo(10.5f, 6); path.moveTo(15.5f, 6); path.lineTo(17, 6); path.addCircle(13, 6, 2.2f, Path.Direction.CW);
                    path.moveTo(3, 14); path.lineTo(4.5f, 14); path.moveTo(9.5f, 14); path.lineTo(17, 14); path.addCircle(7, 14, 2.2f, Path.Direction.CW);
            }
            invalidate();
        }
        @Override protected void onDraw(Canvas c) {
            float k = getWidth() * .5f / 20;
            c.translate(getWidth() * .25f, getHeight() * .25f);
            c.scale(k, k);
            if (icon == 4 && ink != null && ink.length > 1) { body.setShader(new LinearGradient(4, 5, 16, 17, ink, null, Shader.TileMode.CLAMP)); c.drawPath(path, body); }
            else if (icon == 1 || icon == 2) c.drawPath(path, body);
            if (icon != 2) c.drawPath(path, line);
        }
    }
}
