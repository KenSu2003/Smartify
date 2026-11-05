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
      await(() -> !app.client.snapshot().nearby.isEmpty());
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
  public void welcomePreservesCurrentPage() {
    connect();
    main(() -> app.client.disconnect());
    try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(MainActivity.class)) {
      SystemClock.sleep(3000);
      onView(withText("History")).perform(click());
      java.util.concurrent.atomic.AtomicBoolean sawWelcome = new java.util.concurrent.atomic.AtomicBoolean();
      androidx.test.runner.lifecycle.ActivityLifecycleCallback callback = (activity, stage) -> {
        if (!(activity instanceof MainActivity) || stage != androidx.test.runner.lifecycle.Stage.STARTED) return;
        // Capture entry at onStart; test-driver idling can outlast the 2.5-second overlay.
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
