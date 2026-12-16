package org.anakin.aura;

import android.app.Application;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.PowerManager;
import android.os.SystemProperties;
import android.util.Log;

import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;

/**
 * Turns the rear logo off with the screen and back on when it wakes.
 *
 * The MS51 kernel driver only cuts the logo's power at suspend when its mode
 * is 0, so a lit logo stays lit (and drains the battery) all night unless
 * something switches it off. Stock ASUS does that in its framework; here this
 * persistent process does it. Only the sysfs nodes are written: the saved
 * colour/mode props are untouched, so the user's setting survives.
 *
 * persist.vendor.anakin.aura.screenoff = 1 keeps the logo lit with the screen off.
 */
public class AuraApp extends Application {
    private static final String TAG = "AnakinAura";
    static final String SYS = "/sys/class/leds/aura_sync/";
    static final String PROP = "persist.vendor.anakin.aura.";
    static final String KEEP_PROP = PROP + "screenoff";

    private Handler mIo;

    @Override
    public void onCreate() {
        super.onCreate();
        HandlerThread t = new HandlerThread("aura-screen");
        t.start();
        mIo = new Handler(t.getLooper());

        IntentFilter f = new IntentFilter();
        f.addAction(Intent.ACTION_SCREEN_OFF);
        f.addAction(Intent.ACTION_SCREEN_ON);
        registerReceiver(new BroadcastReceiver() {
            @Override
            public void onReceive(Context c, Intent i) {
                boolean on = Intent.ACTION_SCREEN_ON.equals(i.getAction());
                mIo.post(() -> onScreen(on));
            }
        }, f, null, mIo);

        // Started with the screen already off (boot in a pocket, process restart).
        PowerManager pm = getSystemService(PowerManager.class);
        if (pm != null && !pm.isInteractive()) mIo.post(() -> onScreen(false));
    }

    private void onScreen(boolean on) {
        int mode = SystemProperties.getInt(PROP + "mode", 0);
        if (mode == 0) return;                       // logo is off anyway
        if (!on) {
            if (SystemProperties.getBoolean(KEEP_PROP, false)) return;
            write("mode", "0");
            write("apply", "1");
            Log.i(TAG, "screen off: logo off");
        } else {
            write("VDD", "1");
            write("red_pwm", Integer.toString(SystemProperties.getInt(PROP + "r", 255)));
            write("green_pwm", Integer.toString(SystemProperties.getInt(PROP + "g", 0)));
            write("blue_pwm", Integer.toString(SystemProperties.getInt(PROP + "b", 0)));
            write("mode", Integer.toString(mode));
            write("apply", "1");
            Log.i(TAG, "screen on: logo restored (mode " + mode + ")");
        }
    }

    private static void write(String node, String val) {
        try (FileOutputStream f = new FileOutputStream(SYS + node)) {
            f.write(val.getBytes(StandardCharsets.US_ASCII));
        } catch (IOException e) {
            Log.w(TAG, "write " + node + " failed", e);
        }
    }
}
