package edu.duke.smartify;

import android.app.Activity;
import android.app.Application;
import android.app.NotificationManager;
import android.content.SharedPreferences;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;

public final class SmartifyApplication extends Application
    implements Application.ActivityLifecycleCallbacks {
  public static SmartifyApplication instance;
  public SharedPreferences preferences;
  public BraceletClient client;
  public NotificationPolicy policy;
  private final Set<Runnable> observers = new HashSet<>();
  private final Map<String, Forwarded> active = new HashMap<>();
  private final Handler handler = new Handler(Looper.getMainLooper());
  private boolean relaySession, wasReady, listenerReady;
  private boolean simulation;
  private int visibleActivities;
  private long alarmDeadline, phoneAlarmEntryUntil;
  private Integer attemptedSources;
  private Boolean attemptedCalls, attemptedRelay;

  private static final class Forwarded {
    final String packageName;
    final int kind;
    final long uid;

    Forwarded(String p, int k, long u) {
      packageName = p;
      kind = k;
      uid = u;
    }
  }

  @Override
  public void onCreate() {
    super.onCreate();
    instance = this;
    preferences = getSharedPreferences("smartify", MODE_PRIVATE);
    preferences.edit().remove("demo").apply();
    policy = new NotificationPolicy(getPackageName());
    createClient();
    registerActivityLifecycleCallbacks(this);
    AlarmScheduler.channels(this);
  }

  @Override public void onActivityStarted(Activity activity) {
    if (++visibleActivities == 1) client.setForeground(true);
  }

  @Override public void onActivityStopped(Activity activity) {
    if (--visibleActivities == 0) client.setForeground(false);
  }

  @Override public void onActivityCreated(Activity activity, Bundle state) {}
  @Override public void onActivityResumed(Activity activity) {}
  @Override public void onActivityPaused(Activity activity) {}
  @Override public void onActivitySaveInstanceState(Activity activity, Bundle state) {}
  @Override public void onActivityDestroyed(Activity activity) {}

  public boolean demo() {
    return simulation;
  }

  private void createClient() {
    client =
        demo()
            ? new DemoBraceletClient(this, this::changed)
            : new BraceletClient(this, this::changed);
  }

  public void setDemo(boolean demo) {
    if (demo && (getApplicationInfo().flags & android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) == 0) return;
    if (demo == demo()) return;
    client.close();
    wasReady = false;
    attemptedSources = null;
    attemptedCalls = null;
    attemptedRelay = null;
    relaySession = false;
    policy.endSession();
    active.clear();
    simulation = demo;
    createClient();
    if (visibleActivities > 0) client.setForeground(true);
    changed();
  }

  public void observe(Runnable r) {
    observers.add(r);
  }

  public void removeObserver(Runnable r) {
    observers.remove(r);
  }

  public void changed() {
    handler.post(
        () -> {
          if (client == null) return;
          pumpSettings();
          boolean enabled =
              client.snapshot().relayEnabled && "Connected".equals(client.snapshot().connection);
          if (enabled && !relaySession) {
            policy.beginSession(System.currentTimeMillis());
            relaySession = true;
            refreshPolicy();
          } else if (!enabled && relaySession) {
            policy.endSession();
            active.clear();
            relaySession = false;
          }
          for (Runnable r : new ArrayList<>(observers)) r.run();
        });
  }

  private SharedPreferences choices() {
    return getSharedPreferences(demo() ? "demo_choices" : "bracelet_choices", MODE_PRIVATE);
  }

  public boolean phoneAlerts() {
    return choices().getBoolean("phoneAlerts", false);
  }

  public boolean calls() {
    return choices().getBoolean("calls", true);
  }

  public int sources() {
    return choices().getInt("sources", 15);
  }

  public boolean appAllowed(String p) {
    return choices().getBoolean("app:" + p, true);
  }

  public Set<String> discovered() {
    return new HashSet<>(preferences.getStringSet("apps", new HashSet<>()));
  }

  public void discover(String p) {
    if (p.equals(getPackageName())) return;
    Set<String> apps = discovered();
    if (apps.size() < 128 && apps.add(p)) {
      preferences.edit().putStringSet("apps", apps).apply();
      changed();
    }
  }

  public void setPhoneAlerts(boolean value) {
    choices().edit().putBoolean("phoneAlerts", value).apply();
    refreshPolicy();
    if (!value) stopMatching(null, 0);
    attemptedRelay = null;
    changed();
  }

  public void setCalls(boolean value) {
    choices().edit().putBoolean("calls", value).apply();
    refreshPolicy();
    if (!value) stopMatching(null, 1);
    attemptedCalls = null;
    changed();
  }

  public void setApp(String p, boolean value) {
    choices().edit().putBoolean("app:" + p, value).apply();
    policy.setAppAllowed(p, value);
    if (!value) stopMatching(p, 2);
    changed();
  }

  public void setSources(int value) {
    choices().edit().putInt("sources", value).apply();
    attemptedSources = null;
    changed();
  }

  private void refreshPolicy() {
    policy.setMasterEnabled(phoneAlerts());
    policy.setCallsAllowed(calls());
    for (String p : discovered()) policy.setAppAllowed(p, appAllowed(p));
  }

  public void notification(String p, String key, int kind, long posted, boolean summary) {
    handler.post(
        () -> {
          discover(p);
          refreshPolicy();
          if (demo() || !relaySession) return;
          long uid = policy.accept(p, key, kind, posted, summary);
          if (uid != 0) {
            active.put(key, new Forwarded(p, kind, uid));
            client.relayEvent(kind, uid);
          }
        });
  }

  public void removed(String key) {
    handler.post(
        () -> {
          Forwarded f = active.remove(key);
          long uid = policy.removed(key);
          if (f != null && uid != 0) client.removeRelayEvent(f.kind, uid);
        });
  }

  private void stopMatching(String p, int kind) {
    for (String key : new ArrayList<>(active.keySet())) {
      Forwarded f = active.get(key);
      if ((p == null || p.equals(f.packageName)) && (kind == 0 || kind == f.kind)) {
        active.remove(key);
        policy.suppress(key);
        client.removeRelayEvent(f.kind, f.uid);
      }
    }
  }

  private void pumpSettings() {
    BraceletClient.Snapshot s = client.snapshot();
    if (!s.ready) {
      alarmDeadline = 0;
      wasReady = false;
      attemptedSources = null;
      attemptedCalls = null;
      attemptedRelay = null;
      return;
    }
    if (!wasReady) {
      wasReady = true;
      attemptedSources = null;
      attemptedCalls = null;
      attemptedRelay = null;
    }
    if (alarmDeadline != 0) {
      if (!s.ready || System.currentTimeMillis() > alarmDeadline || (sources() & 8) == 0)
        alarmDeadline = 0;
      else if (!s.busy) {
        alarmDeadline = 0;
        client.alarmPreview();
        return;
      }
    }
    if (s.busy) return;
    if (s.settingsSupported) {
      if (attemptedSources == null || attemptedSources != sources()) {
        attemptedSources = sources();
        client.setSourceMask(sources());
        return;
      }
      if (attemptedCalls == null || attemptedCalls != calls()) {
        attemptedCalls = calls();
        client.setCallsAllowed(calls());
        return;
      }
    }
    boolean enabled = phoneAlerts() && (demo() || (notificationAccess() && listenerReady));
    if (s.relaySupported && (attemptedRelay == null || attemptedRelay != enabled)) {
      attemptedRelay = enabled;
      if (s.relayEnabled != enabled) client.setRelayEnabled(enabled);
    }
  }

  void phoneAlarmRang() {
    phoneAlarmEntryUntil = android.os.SystemClock.elapsedRealtime() + 30000;
    changed();
  }

  boolean takePhoneAlarmEntry() {
    boolean recent = phoneAlarmEntryUntil > android.os.SystemClock.elapsedRealtime();
    phoneAlarmEntryUntil = 0;
    return recent;
  }

  public void requestAlarm() {
    if (client.snapshot().ready && (sources() & 8) != 0) {
      alarmDeadline = System.currentTimeMillis() + 30000;
      changed();
    }
  }

  public void listenerReady(boolean ready) {
    listenerReady = ready;
    attemptedRelay = null;
    changed();
  }

  public void retrySettings() {
    attemptedSources = null;
    attemptedCalls = null;
    attemptedRelay = null;
    changed();
  }

  public String settingsStatus() {
    BraceletClient.Snapshot s = client.snapshot();
    if (!s.ready) return "Saved on this phone · syncs when connected";
    if (!s.settingsSupported) return "Controls require the shared bracelet firmware";
    if (s.busy) return "Syncing your choices…";
    if (s.settingsLoaded && s.sourceMask == sources() && s.callsAllowed == calls())
      return "Home and call settings saved on bracelet";
    return "Settings need another sync";
  }

  public boolean notificationAccess() {
    android.content.ComponentName component =
        new android.content.ComponentName(this, PhoneNotificationService.class);
    if (android.os.Build.VERSION.SDK_INT >= 27)
      return getSystemService(NotificationManager.class)
          .isNotificationListenerAccessGranted(component);
    String enabled =
        android.provider.Settings.Secure.getString(
            getContentResolver(), "enabled_notification_listeners");
    if (enabled == null) return false;
    for (String item : enabled.split(":"))
      if (component.equals(android.content.ComponentName.unflattenFromString(item))) return true;
    return false;
  }
}
