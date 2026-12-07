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
    long scheduledAt;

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
        Entry entry =
            new Entry(
                o.getInt("id"),
                o.getInt("hour"),
                o.getInt("minute"),
                o.getString("label"),
                o.getBoolean("enabled"),
                o.getBoolean("daily"));
        entry.scheduledAt = o.optLong("scheduledAt", 0);
        out.add(entry);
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
            .put("daily", e.daily)
            .put("scheduledAt", e.scheduledAt);
      } catch (JSONException ignored) {
      }
      a.put(o);
    }
    c.getSharedPreferences("smartify", 0).edit().putString("alarms", a.toString()).apply();
  }

  static final class Access {
    final boolean exact, notifications, channel;

    Access(boolean exact, boolean notifications, boolean channel) {
      this.exact = exact;
      this.notifications = notifications;
      this.channel = channel;
    }

    String status(Entry e) {
      if (!e.enabled) return "Off";
      if (!exact) return "Allow exact alarms";
      if (!notifications) return "Allow notifications";
      if (!channel) return "Enable alarm notifications";
      return e.scheduledAt > 0 ? "Scheduled" : "Not scheduled";
    }
  }

  static Access access(Context c) {
    NotificationManager notifications = c.getSystemService(NotificationManager.class);
    NotificationChannel channel = notifications.getNotificationChannel("alarms");
    return new Access(
        Build.VERSION.SDK_INT < 31
            || c.getSystemService(AlarmManager.class).canScheduleExactAlarms(),
        notifications.areNotificationsEnabled(),
        channel != null && channel.getImportance() != NotificationManager.IMPORTANCE_NONE);
  }

  private static Intent alarmIntent(Context c, int id) {
    return new Intent(c, AlarmReceiver.class).setAction("edu.duke.smartify.ALARM").putExtra("id", id);
  }

  private static void cancel(Context c, int id) {
    PendingIntent existing = PendingIntent.getBroadcast(c, id, alarmIntent(c, id),
        PendingIntent.FLAG_NO_CREATE | PendingIntent.FLAG_IMMUTABLE);
    if (existing != null) c.getSystemService(AlarmManager.class).cancel(existing);
  }

  private static PendingIntent openAlarms(Context c, int id) {
    Intent open = new Intent(c, MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        .putExtra("route", "Alarms").putExtra("notificationEntry", true);
    return PendingIntent.getActivity(c, id, open,
        PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
  }

  public static void save(Context c, Entry entry) {
    List<Entry> all = entries(c);
    schedule(c, entry, access(c), false);
    int index = 0;
    while (index < all.size() && all.get(index).id != entry.id) index++;
    if (index == all.size()) all.add(entry);
    else all.set(index, entry);
    store(c, all);
  }

  public static void delete(Context c, Entry entry) {
    cancel(c, entry.id);
    List<Entry> all = entries(c);
    all.removeIf(e -> e.id == entry.id);
    store(c, all);
  }

  static void restore(Context c, boolean resuming) {
    List<Entry> all = entries(c);
    Access access = access(c);
    for (Entry e : all) schedule(c, e, access, resuming);
    if (!all.isEmpty()) store(c, all);
  }

  private static void schedule(Context c, Entry e, Access access, boolean resuming) {
    AlarmManager manager = c.getSystemService(AlarmManager.class);
    long previous = e.scheduledAt;
    e.scheduledAt = 0;
    if (!e.enabled || !access.exact) {
      cancel(c, e.id);
      return;
    }
    long now = System.currentTimeMillis();
    // Keep the due occurrence if Android is dispatching it during this minute.
    long at = resuming && previous > 0 && previous / 60000 == now / 60000
        ? previous : AlarmTime.next(e.hour, e.minute, now, ZoneId.systemDefault());
    PendingIntent alarm = PendingIntent.getBroadcast(c, e.id,
        alarmIntent(c, e.id).putExtra("scheduledAt", at),
        PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
    try {
      manager.setAlarmClock(new AlarmManager.AlarmClockInfo(at, openAlarms(c, e.id)), alarm);
      e.scheduledAt = at;
    } catch (SecurityException | IllegalStateException error) {
      cancel(c, e.id);
      android.util.Log.w("Smartify", "Android could not schedule the alarm.", error);
    }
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

  public static void fire(Context c, int id, long scheduledAt) {
    for (Entry e : entries(c)) {
      if (e.id != id || !e.enabled || e.scheduledAt != scheduledAt) continue;
      channels(c);
      Notification n =
          new Notification.Builder(c, "alarms")
              .setSmallIcon(R.drawable.ic_status)
              .setContentTitle(e.label)
              .setContentText("Smartify alarm")
              .setCategory(Notification.CATEGORY_ALARM)
              .setContentIntent(openAlarms(c, id))
              .setAutoCancel(true)
              .build();
      Access access = access(c);
      SmartifyApplication app = SmartifyApplication.instance;
      if (access.notifications && access.channel) {
        c.getSystemService(NotificationManager.class).notify(1000 + id, n);
        if (app != null) app.phoneAlarmRang();
      }
      if (app != null
          && (app.sources() & 8) != 0
          && "Connected".equals(app.client.snapshot().connection)) app.requestAlarm();
      if (!e.daily) e.enabled = false;
      save(c, e);
      break;
    }
  }
}
