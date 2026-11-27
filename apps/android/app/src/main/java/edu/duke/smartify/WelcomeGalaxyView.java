package edu.duke.smartify;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.*;
import android.view.View;

final class WelcomeGalaxyView extends View {
  private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
  private final boolean motion;
  private Bitmap galaxy;
  private ValueAnimator animation;
  private float angle;

  WelcomeGalaxyView(Context context, boolean motion) {
    super(context);
    this.motion = motion;
    setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
  }

  @Override protected void onAttachedToWindow() {
    super.onAttachedToWindow();
    // Cache the star field once; frames only transform its bitmap.
    galaxy = Bitmap.createBitmap(900, 900, Bitmap.Config.ARGB_8888);
    Canvas field = new Canvas(galaxy);
    field.scale(1.5f, 1.5f);
    field.translate(300, 300);
    paint.setShader(new RadialGradient(0, 0, 280,
        new int[] {0x61dfe8f7, 0x21b7bfcd, 0x008e9aaf},
        new float[] {0, .22f, 1}, Shader.TileMode.CLAMP));
    field.drawCircle(0, 0, 280, paint);
    paint.setShader(null);
    for (int i = 0; i < 420; i++) {
      double n = (i + .5) / 420, radius = Math.sqrt(n) * 275;
      double a = (i % 3) * Math.PI * 2 / 3 + n * 6 + Math.sin(i * 13.37) * .28;
      paint.setColor(0xffdfe8f7);
      paint.setAlpha((int) (255 * (.14 + (1 - n) * .45)));
      field.drawCircle((float) (Math.cos(a) * radius), (float) (Math.sin(a) * radius),
          i % 11 == 0 ? 1.8f : .8f, paint);
    }
    paint.setAlpha(255);
    if (!motion) return;
    animation = ValueAnimator.ofFloat(0, 360);
    animation.setDuration(40000);
    animation.setRepeatCount(ValueAnimator.INFINITE);
    animation.setInterpolator(new android.view.animation.LinearInterpolator());
    animation.addUpdateListener(value -> { angle = (float) value.getAnimatedValue(); invalidate(); });
    animation.start();
  }

  @Override protected void onDraw(Canvas canvas) {
    super.onDraw(canvas);
    if (galaxy == null) return;
    float density = getResources().getDisplayMetrics().density;
    float radius = Math.min(getWidth() * .75f, 380 * density);
    canvas.save();
    canvas.translate(getWidth() * .5f, getHeight() * .26f);
    canvas.rotate(-24);
    canvas.scale(radius / 450, radius / 450 * .44f);
    canvas.rotate(angle);
    canvas.drawBitmap(galaxy, -450, -450, paint);
    canvas.restore();
  }

  @Override protected void onWindowVisibilityChanged(int visibility) {
    super.onWindowVisibilityChanged(visibility);
    if (animation == null) return;
    if (visibility == VISIBLE) animation.resume(); else animation.pause();
  }

  @Override protected void onDetachedFromWindow() {
    if (animation != null) animation.cancel();
    galaxy = null;
    super.onDetachedFromWindow();
  }
}
