package edu.duke.smartify;

import static androidx.test.espresso.Espresso.*;
import static androidx.test.espresso.action.ViewActions.*;
import static androidx.test.espresso.assertion.ViewAssertions.*;
import static androidx.test.espresso.matcher.ViewMatchers.*;
import static org.junit.Assert.*;

import android.os.SystemClock;
import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;
import java.util.function.BooleanSupplier;
import org.junit.*;
import org.junit.runner.RunWith;

@RunWith(AndroidJUnit4.class)
public class SmartifyFlowTest {
  private SmartifyApplication app;

  private void main(Runnable action) {
    InstrumentationRegistry.getInstrumentation().runOnMainSync(action);
  }

  private void await(BooleanSupplier condition) {
    long end = SystemClock.elapsedRealtime() + 8000;
    while (SystemClock.elapsedRealtime() < end) {
      final boolean[] done = {false};
      main(() -> done[0] = condition.getAsBoolean());
      if (done[0]) return;
      SystemClock.sleep(50);
    }
    fail("Timed out waiting for application state");
  }

  @Before
  public void setup() {
    app =
        (SmartifyApplication)
            InstrumentationRegistry.getInstrumentation().getTargetContext().getApplicationContext();
    main(
        () -> {
          app.setDemo(true);
          app.client.disconnect();
          app.setSources(15);
          app.setCalls(true);
          app.setPhoneAlerts(false);
        });
  }

  private void connect() {
    main(() -> app.client.connect("demo-bracelet"));
    await(
        () ->
            app.client.snapshot().ready
                && !app.client.snapshot().busy
                && app.client.snapshot().settingsLoaded);
    SystemClock.sleep(1000);
  }

  @Test
  public void normalLaunchUsesRealBraceletAndHidesSimulation() {
    main(() -> {
      app.setDemo(false);
      app.preferences.edit().putBoolean("demo", true).commit();
    });
    try {
      assertFalse(app.demo());
      assertFalse(app.client instanceof DemoBraceletClient);
      try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(MainActivity.class)) {
        SystemClock.sleep(3000);
        onView(withContentDescription("Settings")).perform(click());
        onView(withText("Demo mode")).check(doesNotExist());
        onView(withContentDescription("Bracelet")).perform(click());
        onView(withText("Find signal")).check(doesNotExist());
      }
    } finally {
      main(() -> app.preferences.edit().remove("demo").commit());
    }
  }

  @Test
  public void connectRefreshKeepsThreeEventsAndOfflineHistory() {
    try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(MainActivity.class)) {
      SystemClock.sleep(3000);
      onView(withText("Connect bracelet  ›")).perform(click());
      onView(withText("Scan for bracelet")).perform(click());
      // The client can publish a scan result one frame before the row is rendered.
      android.view.View[] root = new android.view.View[1];
      scenario.onActivity(activity -> root[0] = activity.getWindow().getDecorView());
      await(() -> {
        java.util.ArrayList<android.view.View> matches = new java.util.ArrayList<>();
        root[0].findViewsWithText(matches, "Smartify Demo Bracelet", android.view.View.FIND_VIEWS_WITH_TEXT);
        return matches.stream().anyMatch(android.view.View::isShown);
      });
      onView(withText("Smartify Demo Bracelet")).perform(click());
      await(() -> app.client.snapshot().ready && !app.client.snapshot().busy);
      SystemClock.sleep(1000);
      onView(withText("Connected")).check(matches(isDisplayed()));
      assertEquals(3, app.client.snapshot().events.size());
      long synced = app.client.snapshot().lastSync;
      onView(withText("Test vibration")).perform(click());
      await(() -> app.client.snapshot().message.contains("request accepted"));
      onView(withText("Sync now")).perform(click());
      await(() -> app.client.snapshot().lastSync > synced);
      assertEquals(3, app.client.snapshot().events.size());
      onView(withText("Disconnect")).perform(click());
      await(() -> !app.client.snapshot().ready);
      assertEquals(3, app.client.snapshot().events.size());
    }
  }

  @Test
  public void developerModelIsHiddenFromRegularNavigation() {
    try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(MainActivity.class)) {
      SystemClock.sleep(3000);
      onView(withContentDescription("Bracelet")).perform(click());
      onView(withText("Inside your bracelet")).check(doesNotExist());
      onView(withContentDescription("Settings")).perform(click());
      onView(withText("Bracelet model")).check(doesNotExist());
      onView(withText("Bracelet alerts")).perform(click());
      onView(withText("Doorbell")).check(matches(isDisplayed()));
    }
    android.content.Intent intent = new android.content.Intent(app, MainActivity.class)
        .putExtra("developer_tools", true).putExtra("route", "Settings");
    try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(intent)) {
      SystemClock.sleep(3000);
      onView(withText("Bracelet model")).check(matches(isDisplayed()));
      onView(withText("Demo mode")).check(matches(isDisplayed()));
    }
  }

  @Test
  public void iconButtonsAndVoiceAccessSetupHaveNames() {
    try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(MainActivity.class)) {
      SystemClock.sleep(3000);
      onView(withContentDescription("Settings")).perform(click());
      onView(withText("Voice control")).perform(scrollTo(), click());
      onView(withText("Open accessibility settings")).check(matches(isDisplayed()));
      onView(withText("Tap Scan for bracelet")).check(matches(isDisplayed()));
      onView(withContentDescription("Bracelet")).perform(click());
      onView(withContentDescription("Scan for bracelet")).check(matches(isClickable()));
    }
  }

  @Test
  public void nestedBackRestoresTheOpeningTabAfterRecreation() {
    try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(MainActivity.class)) {
      awaitWelcomeDismissal(scenario);
      onView(withContentDescription("History")).perform(click());
      onView(withContentDescription("Settings")).perform(click());
      onView(withText("Voice control")).perform(click());
      scenario.recreate();
      awaitWelcomeDismissal(scenario);
      androidx.test.espresso.Espresso.pressBack();
      onView(withText("Show welcome")).check(matches(isDisplayed()));
      androidx.test.espresso.Espresso.pressBack();
      onView(org.hamcrest.Matchers.allOf(withText("History"), hasSibling(withContentDescription("Settings"))))
          .check(matches(isDisplayed()));
    }
  }

  @Test
  public void backgroundUpdatesPreserveFocusedControlAndScrollPosition() {
    android.content.Intent intent = new android.content.Intent(app, MainActivity.class)
        .putExtra("route", "Bracelet alerts");
    try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(intent)) {
      awaitWelcomeDismissal(scenario);
      onView(withText("WhatsApp")).perform(scrollTo());
      android.view.View[] focused = new android.view.View[1];
      android.widget.ScrollView[] scroll = new android.widget.ScrollView[1];
      int[] offset = new int[1];
      onView(withText("WhatsApp")).check((v, error) -> {
        if (error != null) throw error;
        focused[0] = v;
        v.setFocusableInTouchMode(true);
        assertTrue(v.requestFocus());
        android.view.ViewParent ancestor = v.getParent();
        while (!(ancestor instanceof android.widget.ScrollView)) ancestor = ancestor.getParent();
        scroll[0] = (android.widget.ScrollView) ancestor;
        offset[0] = scroll[0].getScrollY();
        assertTrue(offset[0] > 0);
      });
      android.widget.Switch[] doorbell = new android.widget.Switch[1];
      onView(withText("Doorbell")).check((v, error) -> {
        if (error != null) throw error;
        doorbell[0] = (android.widget.Switch) v;
      });
      main(() -> {
        app.setSources(0);
        for (int i = 0; i < 5; i++) app.changed();
      });
      await(() -> !doorbell[0].isChecked());
      onView(withText("WhatsApp")).check((v, error) -> {
        if (error != null) throw error;
        assertSame(focused[0], v);
        assertTrue(v.isFocused());
        assertEquals(offset[0], scroll[0].getScrollY());
      });
    }
  }

  @Test
  public void newHistoryKeepsTheVisibleEventInPlace() {
    BraceletClient.Snapshot snapshot = app.client.snapshot();
    java.util.List<EventRepository.Event> original = snapshot.events;
    java.util.List<EventRepository.Event> events = new java.util.ArrayList<>();
    for (int n = 20; n > 0; n--)
      events.add(new EventRepository.Event(1, 1, n, 1, n, n == 10 ? 2 : 1, 1, n * 60000L));
    main(() -> snapshot.events = events);
    android.content.Intent intent = new android.content.Intent(app, MainActivity.class)
        .putExtra("route", "History");
    try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(intent)) {
      awaitWelcomeDismissal(scenario);
      onView(withText("Fire alarm")).perform(scrollTo());
      android.view.View[] anchor = new android.view.View[1];
      int[] before = new int[2];
      onView(withText("Fire alarm")).check((v, error) -> {
        if (error != null) throw error;
        anchor[0] = v;
        v.getLocationOnScreen(before);
      });
      main(() -> {
        java.util.List<EventRepository.Event> updated = new java.util.ArrayList<>(events);
        updated.add(0, new EventRepository.Event(1, 1, 21, 1, 21, 3, 1, 1260000));
        snapshot.events = updated;
        app.changed();
      });
      await(() -> {
        java.util.ArrayList<android.view.View> matches = new java.util.ArrayList<>();
        anchor[0].getRootView().findViewsWithText(matches, "Sound detected", android.view.View.FIND_VIEWS_WITH_TEXT);
        return !matches.isEmpty() && matches.get(0).getHeight() > 0;
      });
      onView(withText("Fire alarm")).check((v, error) -> {
        if (error != null) throw error;
        int[] after = new int[2];
        v.getLocationOnScreen(after);
        assertSame(anchor[0], v);
        assertEquals(before[1], after[1]);
      });
    } finally {
      main(() -> snapshot.events = original);
    }
  }

  @Test
  public void alarmEntryShowsTheSavedRegistrationAndBypassesWelcome() {
    AlarmScheduler.Entry entry = new AlarmScheduler.Entry(278451, 7, 45, "Permission check", true, false);
    main(() -> AlarmScheduler.save(app, entry));
    try {
      AlarmScheduler.Access access = AlarmScheduler.access(app);
      AlarmScheduler.Entry saved = AlarmScheduler.entries(app).stream()
          .filter(e -> e.id == entry.id).findFirst().get();
      assertEquals(access.exact, saved.scheduledAt > 0);
      String expected = "Once · " + (!access.exact ? "Allow exact alarms"
          : !access.notifications ? "Allow notifications" : !access.channel ? "Enable alarm notifications"
          : "Scheduled");
      android.content.Intent intent = new android.content.Intent(app, MainActivity.class)
          .putExtra("notificationEntry", true).putExtra("route", "Alarms");
      try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(intent)) {
        onView(withContentDescription("Continue")).check(doesNotExist());
        onView(withContentDescription("Permission check, " + expected)).check(matches(isDisplayed()));
      }
    } finally {
      main(() -> AlarmScheduler.delete(app, entry));
    }
  }

  @Test
  public void recentAndForegroundAlarmsBypassWelcomeOnce() {
    main(app::phoneAlarmRang);
    android.content.Intent intent = new android.content.Intent(app, MainActivity.class)
        .putExtra("route", "Settings");
    try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(intent)) {
      onView(withContentDescription("Continue")).check(doesNotExist());
      onView(withText("Show welcome")).perform(click());
      onView(withContentDescription("Continue")).check(matches(isDisplayed()));
      AlarmScheduler.Entry alarm = new AlarmScheduler.Entry(278454, 7, 0, "Welcome check", true, false);
      AlarmScheduler.Access access = AlarmScheduler.access(app);
      try {
        main(() -> {
          AlarmScheduler.save(app, alarm);
          AlarmScheduler.fire(app, alarm.id, alarm.scheduledAt);
        });
        if (access.notifications && access.channel) awaitWelcomeDismissal(scenario);
        else {
          onView(withContentDescription("Continue")).check(matches(isDisplayed()));
          onView(withContentDescription("Continue")).perform(click());
          awaitWelcomeDismissal(scenario);
        }
      } finally {
        main(() -> {
          AlarmScheduler.delete(app, alarm);
          app.getSystemService(android.app.NotificationManager.class).cancel(1000 + alarm.id);
        });
      }
      onView(withText("Show welcome")).check(matches(isDisplayed()));
      onView(withText("Show welcome")).perform(click());
      onView(withContentDescription("Continue")).check(matches(isDisplayed()));
    }
  }

  @Test
  public void warmNotificationClosesTheAlarmEditorAndOpensBracelet() {
    android.content.Intent intent = new android.content.Intent(app, MainActivity.class)
        .putExtra("route", "Alarms").putExtra("notificationEntry", true);
    try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(intent)) {
      onView(withText("Add alarm")).perform(click());
      onView(withHint("Label")).check(matches(isDisplayed()));
      scenario.onActivity(activity -> activity.startActivity(
          new android.content.Intent(activity, MainActivity.class)
              .addFlags(android.content.Intent.FLAG_ACTIVITY_SINGLE_TOP)
              .putExtra("route", "Bracelet").putExtra("notificationEntry", true)));
      onView(withContentDescription("Device details")).check(matches(isDisplayed()));
      onView(withHint("Label")).check(doesNotExist());
      onView(withContentDescription("Continue")).check(doesNotExist());
    }
  }

  @Test
  public void reopeningRestoresAnAlarmRemovedByAndroid() throws org.json.JSONException {
    java.util.Calendar soon = java.util.Calendar.getInstance();
    soon.add(java.util.Calendar.MINUTE, 2);
    AlarmScheduler.Entry entry = new AlarmScheduler.Entry(278453,
        soon.get(java.util.Calendar.HOUR_OF_DAY), soon.get(java.util.Calendar.MINUTE),
        "Restored reminder", true, false);
    android.app.AlarmManager manager = app.getSystemService(android.app.AlarmManager.class);
    android.app.AlarmManager.AlarmClockInfo prior = manager.getNextAlarmClock();
    try {
      main(() -> AlarmScheduler.save(app, entry));
      android.content.Intent fire = new android.content.Intent(app, AlarmReceiver.class)
          .setAction("edu.duke.smartify.ALARM").putExtra("id", entry.id);
      android.app.PendingIntent pending = android.app.PendingIntent.getBroadcast(app, entry.id, fire,
          android.app.PendingIntent.FLAG_NO_CREATE | android.app.PendingIntent.FLAG_IMMUTABLE);
      if (pending != null) manager.cancel(pending);
      main(() -> AlarmScheduler.restore(app, true));
      if (entry.scheduledAt > 0 && (prior == null || prior.getTriggerTime() >= entry.scheduledAt))
        assertEquals(entry.scheduledAt, manager.getNextAlarmClock().getTriggerTime());
      org.json.JSONArray records = new org.json.JSONArray(app.preferences.getString("alarms", "[]"));
      for (int i = 0; i < records.length(); i++) {
        org.json.JSONObject record = records.getJSONObject(i);
        if (record.getInt("id") == entry.id) record.put("scheduledAt", 1L);
      }
      app.preferences.edit().putString("alarms", records.toString()).commit();
      main(() -> AlarmScheduler.restore(app, true));
      AlarmScheduler.Entry restored = AlarmScheduler.entries(app).stream()
          .filter(e -> e.id == entry.id).findFirst().get();
      if (AlarmScheduler.access(app).exact) {
        assertTrue(restored.scheduledAt > System.currentTimeMillis());
        if (prior == null || prior.getTriggerTime() >= restored.scheduledAt)
          assertEquals(restored.scheduledAt, manager.getNextAlarmClock().getTriggerTime());
      } else assertEquals(0, restored.scheduledAt);
    } finally {
      main(() -> AlarmScheduler.delete(app, entry));
    }
  }

  @Test
  public void alarmDraftSurvivesRecreation() {
    try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(MainActivity.class)) {
      SystemClock.sleep(3000);
      onView(withContentDescription("Alarms")).perform(click());
      onView(withText("Add alarm")).perform(click());
      onView(withHint("Label")).perform(replaceText("Morning routine"), androidx.test.espresso.action.ViewActions.closeSoftKeyboard());
      scenario.recreate();
      SystemClock.sleep(3000);
      onView(withText("Morning routine")).check(matches(isDisplayed()));
      onView(withText("Cancel")).perform(click());
    }
  }

  @Test
  public void welcomeCanBeReplayedAndContinued() throws Exception {
    android.content.Intent intent = new android.content.Intent(app, MainActivity.class)
        .putExtra("route", "Settings");
    try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(intent)) {
      SystemClock.sleep(3000);
      onView(withText("Show welcome")).perform(click());
      onView(withContentDescription("Continue")).check(matches(isDisplayed()));
      SystemClock.sleep(650);
      android.graphics.Bitmap bitmap = InstrumentationRegistry.getInstrumentation().getUiAutomation().takeScreenshot();
      java.io.File file = new java.io.File(app.getExternalFilesDir(null), "smartify-welcome.png");
      try (java.io.FileOutputStream output = new java.io.FileOutputStream(file)) {
        assertTrue(bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, output));
      }
      bitmap.recycle();
      onView(withContentDescription("Continue")).perform(click());
      awaitWelcomeDismissal(scenario);
      onView(withContentDescription("Continue")).check(doesNotExist());
      onView(withText("Bracelet alerts")).check(matches(isDisplayed()));
      onView(withText("Show welcome")).perform(click());
      scenario.onActivity(activity -> {
        android.widget.FrameLayout content = activity.findViewById(android.R.id.content);
        android.view.ViewGroup root = (android.view.ViewGroup) content.getChildAt(0);
        assertEquals(android.view.View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
            root.getChildAt(0).getImportantForAccessibility());
      });
      androidx.test.espresso.Espresso.pressBack();
      awaitWelcomeDismissal(scenario);
      onView(withContentDescription("Continue")).check(doesNotExist());
      onView(withText("Bracelet alerts")).check(matches(isDisplayed()));
      scenario.onActivity(activity -> {
        android.widget.FrameLayout content = activity.findViewById(android.R.id.content);
        android.view.ViewGroup root = (android.view.ViewGroup) content.getChildAt(0);
        assertEquals(android.view.View.IMPORTANT_FOR_ACCESSIBILITY_AUTO,
            root.getChildAt(0).getImportantForAccessibility());
      });
    }
  }

  private void awaitWelcomeDismissal(ActivityScenario<MainActivity> scenario) {
    final android.view.View[] decor = {null};
    scenario.onActivity(activity -> decor[0] = activity.getWindow().getDecorView());
    await(() -> {
      java.util.ArrayList<android.view.View> matches = new java.util.ArrayList<>();
      decor[0].findViewsWithText(matches, "Continue", android.view.View.FIND_VIEWS_WITH_CONTENT_DESCRIPTION);
      return matches.isEmpty();
    });
  }

  @Test
  public void captureHomeForVisualReview() throws Exception {
    connect();
    try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(MainActivity.class)) {
      SystemClock.sleep(3000);
      android.graphics.Bitmap bitmap =
          InstrumentationRegistry.getInstrumentation().getUiAutomation().takeScreenshot();
      java.io.File file = new java.io.File(app.getExternalFilesDir(null), "smartify-home.png");
      try (java.io.FileOutputStream output = new java.io.FileOutputStream(file)) {
        assertTrue(bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, output));
      }
      bitmap.recycle();
    }
  }

  @Test
  public void offlineChoicesReachSimulatedBracelet() {
    main(
        () -> {
          app.setSources(5);
          app.setCalls(false);
          app.setPhoneAlerts(true);
        });
    connect();
    await(
        () ->
            app.client.snapshot().sourceMask == 5
                && !app.client.snapshot().callsAllowed
                && app.client.snapshot().relayEnabled);
    main(() -> app.client.disconnect());
    connect();
    await(
        () ->
            app.client.snapshot().sourceMask == 5
                && !app.client.snapshot().callsAllowed
                && app.client.snapshot().relayEnabled);
  }

  @Test
  public void mutedAlarmDoesNotSendPreview() {
    connect();
    main(() -> app.setSources(7));
    await(() -> !app.client.snapshot().busy && app.client.snapshot().sourceMask == 7);
    main(() -> app.client.alarmPreview());
    await(() -> app.client.snapshot().message.contains("muted"));
  }

  @Test
  public void alarmWaitsForCurrentSync() {
    connect();
    main(
        () -> {
          app.client.refresh();
          app.requestAlarm();
        });
    await(() -> app.client.snapshot().message.contains("request accepted"));
  }

  @Test
  public void alarmSaveEditDeletePersists() {
    AlarmScheduler.Entry e = new AlarmScheduler.Entry(987654321, 7, 30, "Test alarm", false, false);
    AlarmScheduler.save(app, e);
    assertTrue(AlarmScheduler.entries(app).stream().anyMatch(a -> a.id == e.id && a.hour == 7));
    e.hour = 9;
    AlarmScheduler.save(app, e);
    assertEquals(1, AlarmScheduler.entries(app).stream().filter(a -> a.id == e.id).count());
    assertTrue(AlarmScheduler.entries(app).stream().anyMatch(a -> a.id == e.id && a.hour == 9));
    AlarmScheduler.delete(app, e);
    assertFalse(AlarmScheduler.entries(app).stream().anyMatch(a -> a.id == e.id));
  }

  @Test
  public void staleAlarmBroadcastCannotDisableAnEditedAlarm() {
    AlarmScheduler.Entry entry = new AlarmScheduler.Entry(278452, 9, 0, "Edited reminder", true, false);
    try {
      main(() -> {
        AlarmScheduler.save(app, entry);
        AlarmScheduler.fire(app, entry.id, entry.scheduledAt - 1);
      });
      assertTrue(AlarmScheduler.entries(app).stream().anyMatch(e -> e.id == entry.id && e.enabled));
    } finally {
      main(() -> AlarmScheduler.delete(app, entry));
    }
  }

  @Test
  public void welcomePreservesCurrentPage() {
    connect();
    main(() -> app.client.disconnect());
    try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(MainActivity.class)) {
      SystemClock.sleep(3000);
      onView(withText("History")).perform(click());
      java.util.concurrent.atomic.AtomicBoolean sawWelcome = new java.util.concurrent.atomic.AtomicBoolean();
      androidx.test.runner.lifecycle.ActivityLifecycleCallback callback = (activity, stage) -> {
        if (!(activity instanceof MainActivity) || stage != androidx.test.runner.lifecycle.Stage.STARTED) return;
        java.util.ArrayList<android.view.View> credits = new java.util.ArrayList<>();
        activity.getWindow().getDecorView().findViewsWithText(
            credits, "Ken Su", android.view.View.FIND_VIEWS_WITH_TEXT);
        sawWelcome.set(credits.size() == 1);
      };
      main(() -> androidx.test.runner.lifecycle.ActivityLifecycleMonitorRegistry.getInstance().addLifecycleCallback(callback));
      try {
        scenario.moveToState(androidx.lifecycle.Lifecycle.State.CREATED);
        scenario.moveToState(androidx.lifecycle.Lifecycle.State.RESUMED);
        assertTrue("Welcome must return when the activity starts", sawWelcome.get());
      } finally {
        main(() -> androidx.test.runner.lifecycle.ActivityLifecycleMonitorRegistry.getInstance().removeLifecycleCallback(callback));
      }
      awaitWelcomeDismissal(scenario);
      onView(withText("Saved on this phone")).check(matches(isDisplayed()));
    }
  }
}
