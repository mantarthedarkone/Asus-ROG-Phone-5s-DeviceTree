package org.anakin.aura;

import android.app.Activity;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.SystemProperties;
import android.provider.Settings;
import android.util.Log;
import android.util.TypedValue;
import android.view.Display;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.RadioButton;
import android.widget.RadioGroup;
import android.widget.ScrollView;
import android.widget.SeekBar;
import android.widget.Switch;
import android.widget.TextView;
import android.widget.Toast;

import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Paths;
import java.util.TreeSet;

/**
 * Anakin Control: rear ROG logo + performance profiles.
 *
 * Rear logo: Writes the aura_sync LED nodes directly for live
 * feedback and stores the result in persist.vendor.anakin.aura.* so
 * init.anakin.aura.rc restores it at boot.
 *
 * Display: writes the framework's peak_refresh_rate / min_refresh_rate
 * (Settings.System), the same values Settings uses; they persist.
 *
 * Performance: sets persist.vendor.anakin.perf.profile; init.anakin.perf.rc
 * (root) applies the CPU/GPU limits now and at every boot.
 */
public class AuraActivity extends Activity {
    private static final String TAG = "AnakinAura";
    private static final String SYS = "/sys/class/leds/aura_sync/";
    private static final String PROP = "persist.vendor.anakin.aura.";
    private static final int MODE_OFF = 0, MODE_STATIC = 1;
    private static final long LIVE_DELAY_MS = 40;

    private static final String PERF_PROP = "persist.vendor.anakin.perf.profile";
    private static final String[] PERF_IDS = {"battery", "stock", "maxpower", "fastest"};
    private static final String[] PERF_TITLES = {
        "Battery saver", "Stock", "MaxPower", "Fastest",
    };
    private static final String[] PERF_DESC = {
        "CPU capped at 1.50 / 1.77 / 1.90 GHz, GPU at 540 MHz",
        "Factory behaviour: CPU scales up to 1.80 / 2.42 / 2.995 GHz, GPU up to 840 MHz",
        "GPU up to 850 MHz (needs the IAmTheDarkOne-MaxPower kernel); CPU as Stock. "
            + "More heat and battery drain under GPU load; thermal limits still apply",
        "Every core pinned at full speed (1.80 / 2.42 / 2.995 GHz), all cores online, "
            + "GPU pinned at its top level. Fastest response, but heavy battery drain and heat "
            + "even when idle; thermal limits still apply",
    };
    private static final String GPU = "/sys/class/kgsl/kgsl-3d0/";
    private static final String COOLER = "/sys/class/leds/aura_inbox/";
    private static final String FAN_PROP = "persist.vendor.anakin.fan.level";
    private static final String COOLER_LIGHT_PROP = "persist.vendor.anakin.cooler.light";
    private static final String[] FAN_TITLES = {
        "Off", "Level 1 (50%)", "Level 2 (53%)", "Level 3 (64%)", "Level 4 (67%)", "Max (100%)",
    };
    private static final String CPU = "/sys/devices/system/cpu/cpufreq/policy";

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
    private RadioGroup mRate;
    private Switch mRateLock;
    private TextView mRateStatus;
    private boolean mRateSyncing;
    private RadioGroup mPerf;
    private TextView mPerfStatus;
    private boolean mPerfSyncing;
    private RadioGroup mFan;
    private Switch mCoolerLight;
    private TextView mFanStatus;
    private boolean mFanSyncing;

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        mIoThread = new HandlerThread("aura-io");
        mIoThread.start();
        mIo = new Handler(mIoThread.getLooper());

        loadState();
        setContentView(buildUi());
        syncUi();
        syncRate();
        syncPerf();
        syncFan();
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (mRate != null) syncRate();
        if (mPerf != null) syncPerf();
        if (mFan != null) syncFan();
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
        mSwitch.setText("Light  ");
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

        LinearLayout keepRow = new LinearLayout(this);
        keepRow.setGravity(Gravity.CENTER_VERTICAL);
        keepRow.setPadding(0, dp(16), 0, 0);
        TextView keepLabel = new TextView(this);
        keepLabel.setText("Keep the logo lit while the screen is off");
        keepRow.addView(keepLabel, new LinearLayout.LayoutParams(0, -2, 1f));
        Switch keep = new Switch(this);
        keep.setChecked(SystemProperties.getBoolean(AuraApp.KEEP_PROP, false));
        keep.setOnCheckedChangeListener((v, checked) -> {
            try {
                SystemProperties.set(AuraApp.KEEP_PROP, checked ? "1" : "0");
            } catch (RuntimeException e) {
                Log.w(TAG, "setting " + AuraApp.KEEP_PROP + " failed", e);
            }
        });
        keepRow.addView(keep);
        col.addView(keepRow);

        TextView note = new TextView(this);
        note.setText("Turn Light off to switch the logo off completely; picking a colour or "
                + "preset turns it back on. Unless kept lit, the logo also switches off with "
                + "the screen and comes back when it wakes (a lit logo costs battery all night).");
        note.setTextSize(12);
        note.setAlpha(0.6f);
        note.setPadding(0, dp(8), 0, 0);
        col.addView(note);

        buildRateUi(col);
        buildPerfUi(col);
        buildFanUi(col);

        ScrollView scroll = new ScrollView(this);
        scroll.addView(col);
        return scroll;
    }

    // ---- AeroActive Cooler ----------------------------------------------

    private void buildFanUi(LinearLayout col) {
        TextView title = new TextView(this);
        title.setText("AeroActive Cooler");
        title.setTextSize(22);
        title.setPadding(0, dp(32), 0, dp(4));
        col.addView(title);

        mFanStatus = new TextView(this);
        mFanStatus.setTextSize(12);
        mFanStatus.setAlpha(0.7f);
        mFanStatus.setPadding(0, 0, 0, dp(8));
        mFanStatus.setOnClickListener(v -> syncFan());
        col.addView(mFanStatus);

        mFan = new RadioGroup(this);
        for (int i = 0; i < FAN_TITLES.length; i++) {
            RadioButton rb = new RadioButton(this);
            rb.setId(View.generateViewId());
            rb.setTag(Integer.toString(i));
            rb.setText(FAN_TITLES[i]);
            rb.setPadding(dp(8), dp(6), 0, dp(6));
            mFan.addView(rb);
        }
        mFan.setOnCheckedChangeListener((g, id) -> {
            if (mFanSyncing || id == View.NO_ID) return;
            String level = (String) g.findViewById(id).getTag();
            try {
                SystemProperties.set(FAN_PROP, level);
            } catch (RuntimeException e) {
                Log.w(TAG, "setting " + FAN_PROP + " failed", e);
                Toast.makeText(this, "Could not set fan: " + e.getMessage(),
                        Toast.LENGTH_LONG).show();
                return;
            }
            // The driver needs ~0.5 s per change; read the RPM after it settles.
            mIo.postDelayed(() -> runOnUiThread(this::syncFan), 2500);
        });
        col.addView(mFan);

        LinearLayout lightRow = new LinearLayout(this);
        lightRow.setGravity(Gravity.CENTER_VERTICAL);
        lightRow.setPadding(0, dp(12), 0, 0);
        TextView lightLabel = new TextView(this);
        lightLabel.setText("Cooler light matches the rear logo");
        lightRow.addView(lightLabel, new LinearLayout.LayoutParams(0, -2, 1f));
        mCoolerLight = new Switch(this);
        mCoolerLight.setOnCheckedChangeListener((v, checked) -> {
            if (mFanSyncing) return;
            try {
                SystemProperties.set(COOLER_LIGHT_PROP, checked ? "1" : "0");
            } catch (RuntimeException e) {
                Log.w(TAG, "setting " + COOLER_LIGHT_PROP + " failed", e);
            }
        });
        lightRow.addView(mCoolerLight);
        col.addView(lightRow);

        TextView note = new TextView(this);
        note.setText("Fan level and light are remembered and applied whenever the cooler "
                + "is attached. Cooler buttons: not mapped yet.");
        note.setTextSize(12);
        note.setAlpha(0.6f);
        note.setPadding(0, dp(8), 0, 0);
        col.addView(note);
    }

    private void syncFan() {
        String cur = SystemProperties.get(FAN_PROP, "");
        mFanSyncing = true;
        mFan.clearCheck();
        for (int i = 0; i < mFan.getChildCount(); i++) {
            View v = mFan.getChildAt(i);
            if (cur.equals(v.getTag())) mFan.check(v.getId());
        }
        mCoolerLight.setChecked("1".equals(SystemProperties.get(COOLER_LIGHT_PROP, "")));
        mFanSyncing = false;

        boolean attached = new java.io.File(COOLER + "fan_enable").exists();
        mFan.setAlpha(attached ? 1f : 0.6f);
        if (!attached) {
            mFanStatus.setText("Not connected (attach the cooler to the side USB-C port)");
            return;
        }
        mFanStatus.setText("Connected, reading fan speed...");
        mIo.post(() -> {
            String rpm = read(COOLER + "fan_rpm");
            runOnUiThread(() -> mFanStatus.setText(
                    "Connected. Fan: " + rpm + " RPM (tap to refresh)"));
        });
    }

    // ---- display refresh rate -------------------------------------------

    private static final String PEAK = "peak_refresh_rate";
    private static final String MIN = "min_refresh_rate";

    /** Refresh rates (Hz, rounded) the panel offers at the current resolution. */
    private int[] supportedRates() {
        Display d = getDisplay();
        Display.Mode cur = d.getMode();
        TreeSet<Integer> rates = new TreeSet<>();
        for (Display.Mode m : d.getSupportedModes()) {
            if (m.getPhysicalWidth() == cur.getPhysicalWidth()
                    && m.getPhysicalHeight() == cur.getPhysicalHeight()) {
                rates.add(Math.round(m.getRefreshRate()));
            }
        }
        int[] out = new int[rates.size()];
        int i = 0;
        for (Integer r : rates.descendingSet()) out[i++] = r;
        return out;
    }

    private void buildRateUi(LinearLayout col) {
        TextView title = new TextView(this);
        title.setText("Display");
        title.setTextSize(22);
        title.setPadding(0, dp(32), 0, dp(8));
        col.addView(title);

        TextView sub = new TextView(this);
        sub.setText("Maximum refresh rate");
        sub.setPadding(0, 0, 0, dp(4));
        col.addView(sub);

        mRate = new RadioGroup(this);
        for (int r : supportedRates()) {
            RadioButton rb = new RadioButton(this);
            rb.setId(View.generateViewId());
            rb.setTag(r);
            rb.setText(r + " Hz");
            rb.setPadding(dp(8), dp(6), 0, dp(6));
            mRate.addView(rb);
        }
        mRate.setOnCheckedChangeListener((g, id) -> {
            if (mRateSyncing || id == View.NO_ID) return;
            applyRate();
        });
        col.addView(mRate);

        LinearLayout lockRow = new LinearLayout(this);
        lockRow.setGravity(Gravity.CENTER_VERTICAL);
        lockRow.setPadding(0, dp(12), 0, 0);
        TextView lockLabel = new TextView(this);
        lockLabel.setText("Always run at this rate\n(off: drops to a lower rate when the "
                + "screen is idle, saving battery)");
        lockRow.addView(lockLabel, new LinearLayout.LayoutParams(0, -2, 1f));
        mRateLock = new Switch(this);
        mRateLock.setOnCheckedChangeListener((v, checked) -> {
            if (mRateSyncing) return;
            applyRate();
        });
        lockRow.addView(mRateLock);
        col.addView(lockRow);

        mRateStatus = new TextView(this);
        mRateStatus.setTextSize(12);
        mRateStatus.setAlpha(0.7f);
        mRateStatus.setPadding(0, dp(8), 0, 0);
        col.addView(mRateStatus);
    }

    private void applyRate() {
        int id = mRate.getCheckedRadioButtonId();
        if (id == View.NO_ID) return;
        int r = (Integer) mRate.findViewById(id).getTag();
        try {
            Settings.System.putFloat(getContentResolver(), PEAK, r);
            Settings.System.putFloat(getContentResolver(), MIN, mRateLock.isChecked() ? r : 0f);
        } catch (RuntimeException e) {
            Log.w(TAG, "setting refresh rate failed", e);
            Toast.makeText(this, "Could not set refresh rate: " + e.getMessage(),
                    Toast.LENGTH_LONG).show();
        }
        mIo.postDelayed(() -> runOnUiThread(this::syncRate), 500);
    }

    private void syncRate() {
        int[] rates = supportedRates();
        int top = rates.length > 0 ? rates[0] : 60;
        float peak = Settings.System.getFloat(getContentResolver(), PEAK, top);
        float min = Settings.System.getFloat(getContentResolver(), MIN, 0f);
        // "Force peak refresh rate" in Developer options stores infinity.
        if (Float.isInfinite(peak) || peak <= 0 || peak > top) peak = top;
        int sel = rates.length > 0 ? rates[rates.length - 1] : top;
        for (int r : rates) {
            if (r <= Math.round(peak)) { sel = r; break; }
        }
        mRateSyncing = true;
        for (int i = 0; i < mRate.getChildCount(); i++) {
            View v = mRate.getChildAt(i);
            if (((Integer) v.getTag()) == sel) mRate.check(v.getId());
        }
        mRateLock.setChecked(Float.isInfinite(min) || Math.round(min) >= sel);
        mRateSyncing = false;
        mRateStatus.setText("Now running at "
                + Math.round(getDisplay().getMode().getRefreshRate()) + " Hz");
    }

    // ---- performance ----------------------------------------------------

    private void buildPerfUi(LinearLayout col) {
        TextView title = new TextView(this);
        title.setText("Performance");
        title.setTextSize(22);
        title.setPadding(0, dp(32), 0, dp(8));
        col.addView(title);

        mPerf = new RadioGroup(this);
        boolean oc = gpuHasOverclock();
        for (int i = 0; i < PERF_IDS.length; i++) {
            RadioButton rb = new RadioButton(this);
            rb.setId(View.generateViewId());
            rb.setTag(PERF_IDS[i]);
            rb.setText(PERF_TITLES[i] + "\n" + PERF_DESC[i]);
            rb.setPadding(dp(8), dp(8), 0, dp(8));
            if ("maxpower".equals(PERF_IDS[i]) && !oc) {
                rb.setText(PERF_TITLES[i] + "\n" + PERF_DESC[i]
                        + "\nThis kernel has no GPU level above 840 MHz, so the GPU stays at 840.");
            }
            mPerf.addView(rb);
        }
        mPerf.setOnCheckedChangeListener((g, id) -> {
            if (mPerfSyncing || id == View.NO_ID) return;
            String profile = (String) g.findViewById(id).getTag();
            setProfile(profile);
        });
        col.addView(mPerf);

        mPerfStatus = new TextView(this);
        mPerfStatus.setTextSize(12);
        mPerfStatus.setAlpha(0.7f);
        mPerfStatus.setPadding(0, dp(12), 0, 0);
        col.addView(mPerfStatus);
    }

    private void setProfile(String profile) {
        try {
            SystemProperties.set(PERF_PROP, profile);
        } catch (RuntimeException e) {
            Log.w(TAG, "setting " + PERF_PROP + " failed", e);
            Toast.makeText(this, "Could not set profile: " + e.getMessage(),
                    Toast.LENGTH_LONG).show();
            return;
        }
        if ("fastest".equals(profile)) {
            Toast.makeText(this, "Everything pinned at max: this drains the battery fast",
                    Toast.LENGTH_LONG).show();
        } else if ("maxpower".equals(profile)) {
            Toast.makeText(this, "Overclock on: expect more heat and battery drain",
                    Toast.LENGTH_SHORT).show();
        }
        // init applies the limits asynchronously; refresh the readout shortly.
        mIo.postDelayed(() -> runOnUiThread(this::syncPerf), 600);
    }

    private void syncPerf() {
        String cur = SystemProperties.get(PERF_PROP, "");
        mPerfSyncing = true;
        mPerf.clearCheck();
        for (int i = 0; i < mPerf.getChildCount(); i++) {
            View v = mPerf.getChildAt(i);
            if (cur.equals(v.getTag())) mPerf.check(v.getId());
        }
        mPerfSyncing = false;

        String kernel = read("/proc/sys/kernel/osrelease");
        mPerfStatus.setText("Kernel: " + kernel
                + "\nCPU max: " + ghz(CPU + "0/scaling_max_freq") + " / "
                + ghz(CPU + "4/scaling_max_freq") + " / " + ghz(CPU + "7/scaling_max_freq")
                + " GHz\nCPU min: " + ghz(CPU + "0/scaling_min_freq") + " / "
                + ghz(CPU + "4/scaling_min_freq") + " / " + ghz(CPU + "7/scaling_min_freq")
                + " GHz\nGPU: " + read(GPU + "min_clock_mhz") + " to "
                + mhz(GPU + "max_gpuclk") + " MHz"
                + (cur.isEmpty() ? "\nNo profile set (kernel defaults)" : ""));
    }

    /** True when the kernel offers a GPU level above the stock 840 MHz. */
    private boolean gpuHasOverclock() {
        for (String f : read(GPU + "gpu_available_frequencies").split("\\s+")) {
            try {
                if (Long.parseLong(f) > 840000000L) return true;
            } catch (NumberFormatException e) {
                // ignore
            }
        }
        return false;
    }

    private static String read(String path) {
        try {
            return new String(Files.readAllBytes(Paths.get(path)),
                    StandardCharsets.US_ASCII).trim();
        } catch (IOException e) {
            return "?";
        }
    }

    private static String ghz(String path) {
        try {
            return String.format("%.2f", Long.parseLong(read(path)) / 1e6);
        } catch (NumberFormatException e) {
            return "?";
        }
    }

    private static String mhz(String path) {
        try {
            return Long.toString(Long.parseLong(read(path)) / 1000000);
        } catch (NumberFormatException e) {
            return "?";
        }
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
