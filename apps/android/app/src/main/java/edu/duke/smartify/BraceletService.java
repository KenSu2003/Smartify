package edu.duke.smartify;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Intent;
import android.os.IBinder;

public final class BraceletService extends Service {
  private final Runnable observer =
      () -> {
        if (!"Connected".equals(SmartifyApplication.instance.client.snapshot().connection)
            && !"Connecting".equals(SmartifyApplication.instance.client.snapshot().connection))
          stopSelf();
      };

  @Override
  public int onStartCommand(Intent intent, int flags, int id) {
    if (intent != null && "disconnect".equals(intent.getAction())) {
      SmartifyApplication.instance.client.disconnect();
      stopSelf();
      return START_NOT_STICKY;
    }
    NotificationManager manager = getSystemService(NotificationManager.class);
    manager.createNotificationChannel(
        new NotificationChannel(
            "connection", "Bracelet connection", NotificationManager.IMPORTANCE_LOW));
    PendingIntent open =
        PendingIntent.getActivity(
            this,
            0,
            new Intent(this, MainActivity.class),
            PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
    PendingIntent close =
        PendingIntent.getService(
            this,
            1,
            new Intent(this, BraceletService.class).setAction("disconnect"),
            PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
    startForeground(
        10,
        new Notification.Builder(this, "connection")
            .setSmallIcon(R.drawable.ic_status)
            .setContentTitle("Smartify bracelet")
            .setContentText("Connection active")
            .setContentIntent(open)
            .setOngoing(true)
            .addAction(new Notification.Action.Builder(null, "Disconnect", close).build())
            .build());
    SmartifyApplication.instance.observe(observer);
    return START_NOT_STICKY;
  }

  @Override
  public void onDestroy() {
    SmartifyApplication.instance.removeObserver(observer);
    super.onDestroy();
  }

  @Override
  public IBinder onBind(Intent intent) {
    return null;
  }
}
