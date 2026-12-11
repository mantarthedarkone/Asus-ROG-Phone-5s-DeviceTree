package org.anakin.aura;

import android.app.Activity;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.SystemProperties;
import android.util.Log;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.SeekBar;
import android.widget.Switch;
import android.widget.TextView;
import android.widget.Toast;

import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;

/**
 * Rear ROG logo control. Writes the aura_sync LED nodes directly for live
 * feedback and stores the result in persist.vendor.anakin.aura.* so
 * init.anakin.aura.rc restores it at boot.
 */
public class AuraActivity extends Activity {
    private static final String TAG = "AnakinAura";
    private static final String SYS = "/sys/class/leds/aura_sync/";
    private static final String PROP = "persist.vendor.anakin.aura.";
    private static final int MODE_OFF = 0, MODE_STATIC = 1;
    private static final long LIVE_DELAY_MS = 40;

    private static final int[] PRESETS = {
        0xFFFF0000, 0xFFFF6000, 0xFFFFD000, 0xFF00FF00,
        0xFF00FFFF, 0xFF0000FF, 0xFFA000FF, 0xFFFF00A0, 0xFFFFFFFF,
    };

    private final float[] mHsv = {0f, 1f, 1f};
    private boolean mOn;

    private HandlerThread mIoThread;
    private Handler mIo;
    private final Runnable mLiveApply = this::applyNow;
    private volatile boolean mWarned;

    private ColorWheelView mWheel;
    private SeekBar mValue;
    private Switch mSwitch;
    private View mSwatch;
    private TextView mHex;

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        mIoThread = new HandlerThread("aura-io");
        mIoThread.start();
        mIo = new Handler(mIoThread.getLooper());

        loadState();
        setContentView(buildUi());
        syncUi();
    }

    @Override
    protected void onDestroy() {
        mIoThread.quitSafely();
        super.onDestroy();
    }

    // ---- state ----------------------------------------------------------

    private void loadState() {
        int r = SystemProperties.getInt(PROP + "r", 255);
        int g = SystemProperties.getInt(PROP + "g", 0);
        int bl = SystemProperties.getInt(PROP + "b", 0);
        mOn = SystemProperties.getInt(PROP + "mode", MODE_OFF) != MODE_OFF;
        Color.colorToHSV(Color.rgb(r, g, bl), mHsv);
        if (mHsv[2] < 0.05f) mHsv[2] = 1f;
    }

    private int color() {
        return Color.HSVToColor(mHsv);
    }

    // ---- hardware -------------------------------------------------------

    /** Push the current colour to the LED now (on the IO thread). */
    private void applyNow() {
        int c = color();
        boolean on = mOn;
        write("VDD", "1");
        write("red_pwm", Integer.toString(Color.red(c)));
        write("green_pwm", Integer.toString(Color.green(c)));
        write("blue_pwm", Integer.toString(Color.blue(c)));
        write("mode", Integer.toString(on ? MODE_STATIC : MODE_OFF));
        write("apply", "1");
    }

    private void scheduleLive() {
        mIo.removeCallbacks(mLiveApply);
        mIo.postDelayed(mLiveApply, LIVE_DELAY_MS);
    }

    /** Apply and persist (finger up / switch / preset). */
    private void commit() {
        mIo.removeCallbacks(mLiveApply);
        int c = color();
        boolean on = mOn;
        mIo.post(() -> {
            applyNow();
            try {
                SystemProperties.set(PROP + "r", Integer.toString(Color.red(c)));
                SystemProperties.set(PROP + "g", Integer.toString(Color.green(c)));
                SystemProperties.set(PROP + "b", Integer.toString(Color.blue(c)));
                SystemProperties.set(PROP + "mode", Integer.toString(on ? MODE_STATIC : MODE_OFF));
            } catch (RuntimeException e) {
                Log.w(TAG, "saving props failed", e);
            }
        });
    }

    private void write(String node, String val) {
        try (FileOutputStream f = new FileOutputStream(SYS + node)) {
            f.write(val.getBytes(StandardCharsets.US_ASCII));
        } catch (IOException e) {
            Log.w(TAG, "write " + node + " failed", e);
            if (!mWarned) {
                mWarned = true;
                runOnUiThread(() -> Toast.makeText(this,
                        "Can't write " + SYS + node + ": " + e.getMessage(),
                        Toast.LENGTH_LONG).show());
            }
        }
    }

    // ---- UI -------------------------------------------------------------

    private int dp(int v) {
        return (int) TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v,
                getResources().getDisplayMetrics());
    }

    private View buildUi() {
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(dp(20), dp(24), dp(20), dp(24));

        // Header: title + on/off
        LinearLayout head = new LinearLayout(this);
        head.setGravity(Gravity.CENTER_VERTICAL);
        TextView title = new TextView(this);
        title.setText("Rear logo");
        title.setTextSize(22);
        head.addView(title, new LinearLayout.LayoutParams(0, -2, 1f));
        mSwitch = new Switch(this);
        mSwitch.setOnCheckedChangeListener((v, checked) -> {
            if (checked == mOn) return;
            mOn = checked;
            syncUi();
            commit();
        });
        head.addView(mSwitch);
        col.addView(head);

        // Swatch + hex
        LinearLayout sw = new LinearLayout(this);
        sw.setGravity(Gravity.CENTER_VERTICAL);
        sw.setPadding(0, dp(16), 0, dp(8));
        mSwatch = new View(this);
        sw.addView(mSwatch, new LinearLayout.LayoutParams(dp(40), dp(40)));
        mHex = new TextView(this);
        mHex.setTextSize(16);
        mHex.setPadding(dp(12), 0, 0, 0);
        sw.addView(mHex);
        col.addView(sw);

        // Wheel
        mWheel = new ColorWheelView(this);
        mWheel.setListener((hue, sat, done) -> {
            mHsv[0] = hue;
            mHsv[1] = sat;
            if (!mOn) { mOn = true; }
            syncUi();
            if (done) commit(); else scheduleLive();
        });
        LinearLayout.LayoutParams wl = new LinearLayout.LayoutParams(-1, -2);
        wl.topMargin = dp(8);
        col.addView(mWheel, wl);

        // Brightness
        TextView bl = new TextView(this);
        bl.setText("Brightness");
        bl.setPadding(0, dp(20), 0, dp(4));
        col.addView(bl);
        mValue = new SeekBar(this);
        mValue.setMax(100);
        mValue.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            @Override public void onProgressChanged(SeekBar s, int p, boolean user) {
                if (!user) return;
                mHsv[2] = Math.max(1, p) / 100f;
                if (!mOn) { mOn = true; }
                syncUi();
                scheduleLive();
            }
            @Override public void onStartTrackingTouch(SeekBar s) { }
            @Override public void onStopTrackingTouch(SeekBar s) { commit(); }
        });
        col.addView(mValue);

        // Presets
        TextView pl = new TextView(this);
        pl.setText("Presets");
        pl.setPadding(0, dp(20), 0, dp(8));
        col.addView(pl);
        LinearLayout row = new LinearLayout(this);
        for (int c : PRESETS) {
            View chip = new View(this);
            GradientDrawable d = new GradientDrawable();
            d.setShape(GradientDrawable.OVAL);
            d.setColor(c);
            d.setStroke(dp(1), 0x66888888);
            chip.setBackground(d);
            chip.setOnClickListener(v -> {
                float v2 = mHsv[2];
                Color.colorToHSV(c, mHsv);
                mHsv[2] = v2;
                mOn = true;
                syncUi();
                commit();
            });
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, dp(32), 1f);
            lp.setMargins(dp(3), 0, dp(3), 0);
            row.addView(chip, lp);
        }
        col.addView(row);

        TextView note = new TextView(this);
        note.setText("The logo turns off with the screen and comes back when it wakes.");
        note.setTextSize(12);
        note.setAlpha(0.6f);
        note.setPadding(0, dp(20), 0, 0);
        col.addView(note);

        ScrollView scroll = new ScrollView(this);
        scroll.addView(col);
        return scroll;
    }

    private void syncUi() {
        int c = color();
        mSwitch.setChecked(mOn);
        mWheel.setHueSat(mHsv[0], mHsv[1]);
        mValue.setProgress(Math.round(mHsv[2] * 100));
        GradientDrawable d = new GradientDrawable();
        d.setShape(GradientDrawable.OVAL);
        d.setColor(mOn ? c : Color.DKGRAY);
        d.setStroke(dp(1), 0x66888888);
        mSwatch.setBackground(d);
        mHex.setText(mOn ? String.format("#%06X  (%d, %d, %d)", c & 0xFFFFFF,
                Color.red(c), Color.green(c), Color.blue(c)) : "Off");
        float a = mOn ? 1f : 0.4f;
        mWheel.setAlpha(a);
        mValue.setAlpha(a);
    }
}
