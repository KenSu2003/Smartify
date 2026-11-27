package edu.duke.smartify;

import android.app.*;
import android.content.*;
import android.media.AudioAttributes;
import android.media.RingtoneManager;
import android.os.Build;
import java.time.ZoneId;
import java.util.*;
import org.json.*;

public final class AlarmScheduler {
  public static final class Entry {
    public int id, hour, minute;
    public String label;
    public boolean enabled, daily;

    Entry(int id, int h, int m, String l, boolean e, boolean d) {
      this.id = id;
      hour = h;
      minute = m;
      label = l;
      enabled = e;
      daily = d;
    }

    public String time() {
      return String.format(Locale.US, "%02d:%02d", hour, minute);
    }
  }

  private AlarmScheduler() {}

  public static List<Entry> entries(Context context) {
    List<Entry> out = new ArrayList<>();
    try {
      JSONArray a =
          new JSONArray(context.getSharedPreferences("smartify", 0).getString("alarms", "[]"));
      for (int i = 0; i < a.length(); i++) {
        JSONObject o = a.getJSONObject(i);
        out.add(
            new Entry(
                o.getInt("id"),
                o.getInt("hour"),
                o.getInt("minute"),
                o.getString("label"),
                o.getBoolean("enabled"),
                o.getBoolean("daily")));
      }
    } catch (JSONException ignored) {
    }
    return out;
  }

  private static void store(Context c, List<Entry> all) {
    JSONArray a = new JSONArray();
    for (Entry e : all) {
      JSONObject o = new JSONObject();
      try {
        o.put("id", e.id)
            .put("hour", e.hour)
            .put("minute", e.minute)
            .put("label", e.label)
            .put("enabled", e.enabled)
            .put("daily", e.daily);
      } catch (JSONException ignored) {
      }
      a.put(o);
    }
    c.getSharedPreferences("smartify", 0).edit().putString("alarms", a.toString()).apply();
  }

  public static boolean exactAllowed(Context c) {
    return Build.VERSION.SDK_INT < 31
        || c.getSystemService(AlarmManager.class).canScheduleExactAlarms();
  }

  private static PendingIntent pending(Context c, int id) {
    return PendingIntent.getBroadcast(
        c,
        id,
        new Intent(c, AlarmReceiver.class).setAction("edu.duke.smartify.ALARM").putExtra("id", id),
        PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
  }

  public static void save(Context c, Entry entry) {
    List<Entry> all = entries(c);
    all.removeIf(e -> e.id == entry.id);
    all.add(entry);
    store(c, all);
    schedule(c, entry);
  }

  public static void delete(Context c, Entry entry) {
    c.getSystemService(AlarmManager.class).cancel(pending(c, entry.id));
    List<Entry> all = entries(c);
    all.removeIf(e -> e.id == entry.id);
    store(c, all);
  }

  public static void restore(Context c) {
    for (Entry e : entries(c)) schedule(c, e);
  }

  private static void schedule(Context c, Entry e) {
    AlarmManager manager = c.getSystemService(AlarmManager.class);
    manager.cancel(pending(c, e.id));
    if (!e.enabled || !exactAllowed(c)) return;
    long at = AlarmTime.next(e.hour, e.minute, System.currentTimeMillis(), ZoneId.systemDefault());
    PendingIntent show =
        PendingIntent.getActivity(
            c,
            e.id,
            new Intent(c, MainActivity.class).putExtra("route", "Alarms"),
            PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
    manager.setAlarmClock(new AlarmManager.AlarmClockInfo(at, show), pending(c, e.id));
  }

  public static void channels(Context c) {
    NotificationChannel channel =
        new NotificationChannel("alarms", "Smartify alarms", NotificationManager.IMPORTANCE_HIGH);
    channel.enableVibration(true);
    channel.setSound(
        RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
        new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build());
    c.getSystemService(NotificationManager.class).createNotificationChannel(channel);
  }

  public static void fire(Context c, int id) {
    for (Entry e : entries(c)) {
      if (e.id != id || !e.enabled) continue;
      channels(c);
      PendingIntent open =
          PendingIntent.getActivity(
              c,
              id,
              new Intent(c, MainActivity.class).putExtra("route", "Alarms"),
              PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
      Notification n =
          new Notification.Builder(c, "alarms")
              .setSmallIcon(R.drawable.ic_status)
              .setContentTitle(e.label)
              .setContentText("Smartify alarm")
              .setCategory(Notification.CATEGORY_ALARM)
              .setContentIntent(open)
              .setAutoCancel(true)
              .build();
      c.getSystemService(NotificationManager.class).notify(1000 + id, n);
      SmartifyApplication app = SmartifyApplication.instance;
      if (app != null
          && (app.sources() & 8) != 0
          && "Connected".equals(app.client.snapshot().connection)) app.requestAlarm();
      if (!e.daily) e.enabled = false;
      save(c, e);
      break;
    }
  }
}
