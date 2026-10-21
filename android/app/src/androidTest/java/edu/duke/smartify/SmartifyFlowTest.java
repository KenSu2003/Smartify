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
  public void connectRefreshKeepsThreeEventsAndOfflineHistory() {
    try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(MainActivity.class)) {
      SystemClock.sleep(1900);
      onView(withText("Connect bracelet  ›")).perform(click());
      onView(withText("Scan for bracelet")).perform(click());
      await(() -> !app.client.snapshot().nearby.isEmpty());
      onView(withText("Smartify Demo Bracelet")).perform(click());
      await(() -> app.client.snapshot().ready && !app.client.snapshot().busy);
      SystemClock.sleep(1000);
      onView(withText("Connected")).check(matches(isDisplayed()));
      assertEquals(3, app.client.snapshot().events.size());
      long synced = app.client.snapshot().lastSync;
      onView(withText("Test vibration")).perform(click());
      await(() -> app.client.snapshot().message.contains("request accepted"));
      onView(withText("Refresh information")).perform(click());
      await(() -> app.client.snapshot().lastSync > synced);
      assertEquals(3, app.client.snapshot().events.size());
      onView(withText("Disconnect")).perform(click());
      await(() -> !app.client.snapshot().ready);
      assertEquals(3, app.client.snapshot().events.size());
    }
  }

  @Test
  public void alarmDraftSurvivesRecreation() {
    try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(MainActivity.class)) {
      SystemClock.sleep(1900);
      onView(withContentDescription("Alarms")).perform(click());
      onView(withText("Add alarm")).perform(click());
      onView(withHint("Label")).perform(replaceText("Morning routine"), androidx.test.espresso.action.ViewActions.closeSoftKeyboard());
      scenario.recreate();
      SystemClock.sleep(1900);
      onView(withText("Morning routine")).check(matches(isDisplayed()));
      onView(withText("Cancel")).perform(click());
    }
  }

  @Test
  public void captureHomeForVisualReview() throws Exception {
    connect();
    try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(MainActivity.class)) {
      SystemClock.sleep(1900);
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
  public void welcomePreservesCurrentPage() {
    connect();
    main(() -> app.client.disconnect());
    try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(MainActivity.class)) {
      SystemClock.sleep(1900);
      onView(withText("History")).perform(click());
      scenario.moveToState(androidx.lifecycle.Lifecycle.State.CREATED);
      scenario.moveToState(androidx.lifecycle.Lifecycle.State.RESUMED);
      onView(withText("Ken · Raul · Tianji")).check(matches(isDisplayed()));
      SystemClock.sleep(1900);
      onView(withText("Saved on this phone")).check(matches(isDisplayed()));
    }
  }
}
