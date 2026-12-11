package org.anakin.aura;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.ComposeShader;
import android.graphics.Paint;
import android.graphics.PorterDuff;
import android.graphics.RadialGradient;
import android.graphics.Shader;
import android.graphics.SweepGradient;
import android.view.MotionEvent;
import android.view.View;

/** Hue (angle) / saturation (radius) disc. Value is handled outside. */
public class ColorWheelView extends View {

    public interface Listener {
        /** @param done true on finger up (commit), false while dragging. */
        void onHueSat(float hue, float sat, boolean done);
    }

    private final Paint mWheel = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint mRing = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint mFill = new Paint(Paint.ANTI_ALIAS_FLAG);
    private float mHue, mSat = 1f;
    private float mCx, mCy, mR;
    private Listener mListener;

    public ColorWheelView(Context c) {
        super(c);
        mRing.setStyle(Paint.Style.STROKE);
        mRing.setColor(Color.WHITE);
        mRing.setStrokeWidth(6f);
        mRing.setShadowLayer(6f, 0, 0, Color.BLACK);
        setLayerType(LAYER_TYPE_SOFTWARE, null); // shadow + compose shader
    }

    public void setListener(Listener l) { mListener = l; }

    public void setHueSat(float hue, float sat) {
        mHue = hue;
        mSat = sat;
        invalidate();
    }

    @Override
    protected void onMeasure(int w, int h) {
        int size = Math.min(MeasureSpec.getSize(w), MeasureSpec.getSize(h));
        if (MeasureSpec.getMode(h) == MeasureSpec.UNSPECIFIED) size = MeasureSpec.getSize(w);
        setMeasuredDimension(size, size);
    }

    @Override
    protected void onSizeChanged(int w, int h, int ow, int oh) {
        mCx = w / 2f;
        mCy = h / 2f;
        mR = Math.min(w, h) / 2f - 24f;
        int[] hues = new int[13];
        for (int i = 0; i < hues.length; i++) {
            hues[i] = Color.HSVToColor(new float[] {(i * 30) % 360, 1f, 1f});
        }
        Shader sweep = new SweepGradient(mCx, mCy, hues, null);
        Shader radial = new RadialGradient(mCx, mCy, mR, Color.WHITE, 0x00FFFFFF,
                Shader.TileMode.CLAMP);
        mWheel.setShader(new ComposeShader(sweep, radial, PorterDuff.Mode.SRC_OVER));
    }

    @Override
    protected void onDraw(Canvas c) {
        c.drawCircle(mCx, mCy, mR, mWheel);
        double a = Math.toRadians(mHue);
        float x = mCx + (float) (Math.cos(a) * mSat * mR);
        float y = mCy + (float) (Math.sin(a) * mSat * mR);
        mFill.setColor(Color.HSVToColor(new float[] {mHue, mSat, 1f}));
        c.drawCircle(x, y, 22f, mFill);
        c.drawCircle(x, y, 22f, mRing);
    }

    @Override
    public boolean onTouchEvent(MotionEvent e) {
        int act = e.getActionMasked();
        if (act != MotionEvent.ACTION_DOWN && act != MotionEvent.ACTION_MOVE
                && act != MotionEvent.ACTION_UP) {
            return true;
        }
        getParent().requestDisallowInterceptTouchEvent(act != MotionEvent.ACTION_UP);
        float dx = e.getX() - mCx, dy = e.getY() - mCy;
        float hue = (float) Math.toDegrees(Math.atan2(dy, dx));
        if (hue < 0) hue += 360f;
        float sat = Math.min(1f, (float) Math.hypot(dx, dy) / mR);
        setHueSat(hue, sat);
        if (mListener != null) mListener.onHueSat(hue, sat, act == MotionEvent.ACTION_UP);
        return true;
    }
}
