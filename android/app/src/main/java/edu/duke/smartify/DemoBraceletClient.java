package edu.duke.smartify;

import android.content.Context;
import android.content.SharedPreferences;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

/** A separate, persistent simulation. It never opens Bluetooth or forwards notifications. */
public final class DemoBraceletClient extends BraceletClient {
  private static final long DEVICE = 0x12345678L, BOOT = 20261021L;
  private final SharedPreferences preferences;
  private long session;
  private boolean closed;

  public DemoBraceletClient(Context context, Listener listener) {
    super(context, listener, true);
    preferences = this.context.getSharedPreferences("demo_bracelet_settings", Context.MODE_PRIVATE);
    state.sourceMask = preferences.getInt("sources", 15);
    state.callsAllowed = preferences.getBoolean("calls", true);
    state.message = "Demo mode. Connect the simulated bracelet to explore.";
  }

  private void later(long delay, Runnable action) {
    long token = session;
    main.postDelayed(
        () -> {
          if (token == session && !closed) action.run();
        },
        delay);
  }

  private boolean available() {
    if (!state.ready) {
      state.message = "Connect the demo bracelet first.";
      changed();
      return false;
    }
    if (state.busy) return false;
    return true;
  }

  private void finish(String message) {
    state.busy = false;
    state.message = message;
    changed();
  }

  @Override
  public void scan() {
    run(
        () -> {
          if (closed) return;
          session++;
          state.connection = "Scanning";
          state.message = "Finding the demo bracelet…";
          state.nearby = Collections.emptyList();
          changed();
          later(
              450,
              () -> {
                state.connection = "Disconnected";
                state.nearby =
                    Collections.singletonList(
                        new NearbyDevice("demo-bracelet", "Smartify Demo Bracelet", -48));
                state.message = "Choose the demo bracelet.";
                changed();
              });
        });
  }

  @Override
  public void connect(String address) {
    run(
        () -> {
          if (closed) return;
          session++;
          state.connection = "Connecting";
          state.busy = true;
          state.message = "Connecting the demo bracelet…";
          changed();
          later(
              500,
              () -> {
                state.connection = "Connected";
                state.ready = true;
                state.busy = false;
                state.deviceID = DEVICE;
                state.info = new BraceletProtocol.DeviceInfo(DEVICE, BOOT, 6, 2, 4);
                state.settingsSupported = true;
                state.settingsLoaded = true;
                state.relaySupported = true;
                state.relayEnabled = false;
                refresh();
              });
        });
  }

  @Override
  public void disconnect() {
    run(
        () -> {
          session++;
          state.connection = "Disconnected";
          state.ready = false;
          state.busy = false;
          state.relayEnabled = false;
          state.info = null;
          state.settingsSupported = false;
          state.relaySupported = false;
          state.settingsLoaded = false;
          state.message = "Demo disconnected. Saved demo history is available.";
          changed();
        });
  }

  @Override
  public void close() {
    run(
        () -> {
          disconnect();
          closed = true;
        });
  }

  @Override
  public void refresh() {
    run(
        () -> {
          if (!available()) return;
          state.busy = true;
          state.message = "Syncing demo events…";
          changed();
          later(
              450,
              () -> {
                try {
                  long now = System.currentTimeMillis();
                  EventRepository.DeviceHistory history = repository.device(DEVICE);
                  List<BraceletProtocol.WireEvent> events = new ArrayList<>();
                  if (history == null) {
                    events.add(new BraceletProtocol.WireEvent(1, 0x1101, 420, 1, 1, 1));
                    events.add(new BraceletProtocol.WireEvent(2, 0x1102, 180, 2, 3, 1));
                    events.add(new BraceletProtocol.WireEvent(3, 0x1103, 45, 3, 2, 0));
                  } else {
                    List<EventRepository.Event> saved = history.events;
                    for (int i = saved.size() - 1; i >= 0; i--) {
                      EventRepository.Event e = saved.get(i);
                      if (e.boot == BOOT)
                        events.add(
                            new BraceletProtocol.WireEvent(
                                e.sequence,
                                e.source,
                                Math.max(0, (now - e.occurredAt) / 1000),
                                e.sourceEventID,
                                e.kind,
                                e.outcome));
                    }
                    if (events.size() > 32)
                      events = new ArrayList<>(events.subList(events.size() - 32, events.size()));
                  }
                  long newest = events.isEmpty() ? 0 : events.get(events.size() - 1).sequence;
                  restoreHistory(
                      repository.merge(
                          DEVICE,
                          new BraceletProtocol.SyncSnapshot(
                              2, 1, BOOT, events.size(), newest > 32 ? 1 : 0, newest),
                          events,
                          now));
                  finish("Demo sync complete. These are simulated events.");
                } catch (IllegalArgumentException | IllegalStateException error) {
                  finish(error.getMessage());
                }
              });
        });
  }

  @Override
  public void preview() {
    demoPreview(false);
  }

  @Override
  public void alarmPreview() {
    demoPreview(true);
  }

  private void demoPreview(boolean alarm) {
    run(
        () -> {
          if (!available()) return;
          if (alarm && (state.sourceMask & 8) == 0) {
            finish("Smartify alarm vibrations are muted in Demo mode.");
            return;
          }
          state.busy = true;
          state.message = "Sending a simulated vibration request…";
          changed();
          later(400, () -> finish("Demo request accepted. No physical bracelet vibrated."));
        });
  }

  @Override
  public void loadSettings() {
    run(
        () -> {
          if (available()) {
            state.settingsLoaded = true;
            finish("Demo bracelet alert settings refreshed.");
          }
        });
  }

  @Override
  public void setSourceMask(int mask) {
    run(
        () -> {
          if ((mask & ~15) != 0 || !available()) return;
          state.busy = true;
          state.message = "Saving demo alert settings…";
          changed();
          later(
              350,
              () -> {
                if (preferences.edit().putInt("sources", mask).commit()) {
                  state.sourceMask = mask;
                  finish("Demo bracelet alert settings saved.");
                } else finish("Demo settings could not be saved. Try again.");
              });
        });
  }

  @Override
  public void setCallsAllowed(boolean allowed) {
    run(
        () -> {
          if (!available()) return;
          state.busy = true;
          state.message = "Saving demo call alerts…";
          changed();
          later(
              350,
              () -> {
                if (preferences.edit().putBoolean("calls", allowed).commit()) {
                  state.callsAllowed = allowed;
                  finish("Demo call alert setting saved.");
                } else finish("Demo settings could not be saved. Try again.");
              });
        });
  }

  @Override
  public void setRelayEnabled(boolean enabled) {
    run(
        () -> {
          if (!available()) return;
          state.busy = true;
          state.message = "Updating simulated phone alerts…";
          changed();
          later(
              350,
              () -> {
                state.relayEnabled = enabled;
                finish(
                    enabled
                        ? "Demo phone alerts enabled. No system notifications are forwarded."
                        : "Demo phone alerts disabled.");
              });
        });
  }

  @Override
  public void relayEvent(int kind, long uid) {
    /* System notifications stay out of Demo mode. */
  }

  @Override
  public void removeRelayEvent(int kind, long uid) {
    /* System notifications stay out of Demo mode. */
  }

  public void simulateNotification(int kind) {
    run(
        () -> {
          if (!available() || (kind != 1 && kind != 2)) return;
          if (!state.relayEnabled) {
            finish("Demo phone alerts are off. Enable them to preview a phone alert.");
            return;
          }
          if (kind == 1 && !state.callsAllowed) {
            finish("Demo incoming call muted by your call setting.");
            return;
          }
          state.busy = true;
          state.message =
              kind == 1 ? "Simulating an incoming call…" : "Simulating an app notification…";
          changed();
          later(
              400,
              () ->
                  finish(
                      kind == 1
                          ? "Demo call accepted. No physical bracelet vibrated."
                          : "Demo app alert accepted. No notification content was used."));
        });
  }
}
