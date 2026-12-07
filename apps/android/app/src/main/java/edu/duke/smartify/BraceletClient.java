package edu.duke.smartify;

import android.Manifest;
import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothDevice;
import android.bluetooth.BluetoothGatt;
import android.bluetooth.BluetoothGattCallback;
import android.bluetooth.BluetoothGattCharacteristic;
import android.bluetooth.BluetoothGattDescriptor;
import android.bluetooth.BluetoothGattService;
import android.bluetooth.BluetoothManager;
import android.bluetooth.BluetoothProfile;
import android.bluetooth.le.BluetoothLeScanner;
import android.bluetooth.le.ScanCallback;
import android.bluetooth.le.ScanFilter;
import android.bluetooth.le.ScanResult;
import android.bluetooth.le.ScanSettings;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.ParcelUuid;
import android.os.SystemClock;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

public class BraceletClient {
  public interface Listener {
    void onStateChanged();
  }

  public static final class NearbyDevice {
    public final String address, name;
    public final int rssi;

    public NearbyDevice(String address, String name, int rssi) {
      this.address = address;
      this.name = name == null || name.isEmpty() ? "Smartify bracelet" : name;
      this.rssi = rssi;
    }
  }

  public static class Snapshot {
    public String connection = "Disconnected", message = "";
    public long deviceID, lastSync;
    public BraceletProtocol.DeviceInfo info;
    public List<EventRepository.Event> events = Collections.emptyList();
    public List<NearbyDevice> nearby = Collections.emptyList();
    public boolean relaySupported,
        settingsSupported,
        settingsLoaded,
        callsAllowed = true,
        busy,
        relayEnabled,
        demo,
        ready,
        reconnecting,
        prototype,
        historyBreak;
    public int sourceMask = 15, receiver;
  }

  protected final Context context;
  protected final Handler main = new Handler(Looper.getMainLooper());
  protected final Listener listener;
  protected final Snapshot state = new Snapshot();
  protected final EventRepository repository;
  private BluetoothGatt gatt;
  private BluetoothLeScanner scanner;
  private ScanCallback scanCallback;
  private final Map<String, NearbyDevice> nearby = new LinkedHashMap<>();
  private final Map<UUID, BluetoothGattCharacteristic> chars = new LinkedHashMap<>();
  private final ArrayDeque<Operation> operations = new ArrayDeque<>();
  private final ArrayDeque<long[]> relayQueue = new ArrayDeque<>();
  private final SharedPreferences connectionPrefs;
  private final BraceletContinuity.Recovery recovery;
  private BraceletContinuity.EventUpdates updates = new BraceletContinuity.EventUpdates();
  private boolean foreground, serviceActive, revisionSubscribed, skipRevision;
  private Runnable retryTimer, pollTimer;
  private Operation current;
  private Pending pending;
  private boolean syncSupported, settingsSubscribed, relaySubscribed, stopping, closed;
  private long nextRequest = 1, generation;
  private Runnable handshakeTimer, syncTimer, scanTimer, pendingTimer;
  private long syncID, syncCapturedAt;
  private BraceletProtocol.SyncSnapshot syncSnapshot;
  private final List<BraceletProtocol.WireEvent> syncEvents = new ArrayList<>();

  public BraceletClient(Context context, Listener listener) {
    this(context, listener, false);
  }

  protected BraceletClient(Context context, Listener listener, boolean demo) {
    this.context = context.getApplicationContext();
    this.listener = listener;
    connectionPrefs = this.context.getSharedPreferences("bracelet_connection", Context.MODE_PRIVATE);
    recovery =
        new BraceletContinuity.Recovery(demo ? null : connectionPrefs.getString("address", null));
    SharedPreferences prefs =
        this.context.getSharedPreferences(
            demo ? "demo_event_history" : "bracelet_event_history", Context.MODE_PRIVATE);
    repository =
        new EventRepository(
            new EventRepository.Storage() {
              public String load() {
                return prefs.getString("complete_snapshots", null);
              }

              public boolean save(String value) {
                String previous = prefs.getString("complete_snapshots", null);
                if (prefs.edit().putString("complete_snapshots", value).commit()) return true;
                prefs.edit().putString("complete_snapshots", previous).commit();
                return false;
              }
            });
    state.demo = demo;
    restoreHistory(repository.latest());
    if (repository.loadError() != null) state.message = repository.loadError();
  }

  public Snapshot snapshot() {
    return state;
  }

  protected void changed() {
    if (listener != null) listener.onStateChanged();
  }

  protected void run(Runnable action) {
    if (Looper.myLooper() == Looper.getMainLooper()) action.run();
    else main.post(action);
  }

  protected void restoreHistory(EventRepository.DeviceHistory history) {
    if (history == null) return;
    state.deviceID = history.deviceID;
    state.events = history.events;
    state.lastSync = history.lastSync;
    state.receiver = history.receiver;
    state.historyBreak = history.historyBreak;
  }

  private boolean permissions() {
    if (Build.VERSION.SDK_INT >= 31)
      return context.checkSelfPermission(Manifest.permission.BLUETOOTH_SCAN)
              == PackageManager.PERMISSION_GRANTED
          && context.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT)
              == PackageManager.PERMISSION_GRANTED;
    return context.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)
        == PackageManager.PERMISSION_GRANTED;
  }

  private BluetoothAdapter adapter() {
    BluetoothManager manager = context.getSystemService(BluetoothManager.class);
    return manager == null ? null : manager.getAdapter();
  }

  void setForeground(boolean visible) {
    if (closed || state.demo || foreground == visible) return;
    foreground = visible;
    if (!visible) {
      cancelPoll();
      updates.backgrounded();
      if (!serviceActive && retryTimer != null) cancelRetry();
      return;
    }
    if (usable() && syncSupported) {
      requestForegroundSync();
    } else if (gatt == null && scanCallback == null && retryTimer == null) {
      recovery.resetAttempts();
      if (scheduleReconnect()) changed();
    }
  }

  void setServiceActive(boolean active) {
    serviceActive = active;
    if (!active && !foreground && retryTimer != null) cancelRetry();
  }

  private void cancelRetry() {
    if (retryTimer != null) main.removeCallbacks(retryTimer);
    retryTimer = null;
    state.reconnecting = false;
    if ("Reconnecting".equals(state.connection)) state.connection = "Disconnected";
  }

  private boolean scheduleReconnect() {
    long delay = recovery.nextDelayMillis(!closed && (foreground || serviceActive) && permissions());
    if (delay < 0) return false;
    state.reconnecting = true;
    state.connection = "Reconnecting";
    state.message = "Reconnecting to your bracelet…";
    retryTimer = () -> {
      retryTimer = null;
      if (closed || (!foreground && !serviceActive) || !permissions() || recovery.address() == null) {
        cancelRetry();
        message("Connection paused. Check Bluetooth access.");
        return;
      }
      openConnection(recovery.address(), true);
    };
    main.postDelayed(retryTimer, delay);
    return true;
  }

  private void cancelPoll() {
    if (pollTimer != null) main.removeCallbacks(pollTimer);
    pollTimer = null;
  }

  private void schedulePoll() {
    cancelPoll();
    if (!foreground || !usable() || !syncSupported || revisionSubscribed) return;
    pollTimer = () -> {
      pollTimer = null;
      requestForegroundSync();
    };
    main.postDelayed(pollTimer, 8000);
  }

  private void requestForegroundSync() {
    updates.requestForegroundSync();
    drainEventSync();
  }

  private void drainEventSync() {
    if (updates.beginIfIdle(usable() && syncSupported && !state.busy && current == null))
      refresh();
  }

  public void scan() {
    run(
        () -> {
          if (closed) return;
          if (gatt != null) {
            message("Disconnect your bracelet before scanning.");
            return;
          }
          cancelRetry();
          stopScan();
          if (!permissions()) {
            message("Allow Bluetooth access to find your bracelet.");
            return;
          }
          try {
            BluetoothAdapter adapter = adapter();
            if (adapter == null || !adapter.isEnabled()) {
              message("Turn on Bluetooth to find your bracelet.");
              return;
            }
            scanner = adapter.getBluetoothLeScanner();
            if (scanner == null) {
              message("Bluetooth scanning is unavailable.");
              return;
            }
            nearby.clear();
            state.nearby = Collections.emptyList();
            state.connection = "Scanning";
            state.message = "Searching for bracelet…";
            changed();
            final long token = ++generation;
            scanCallback =
                new ScanCallback() {
                  @Override
                  public void onScanResult(int type, ScanResult result) {
                    main.post(
                        () -> {
                          if (token != generation || scanCallback != this) return;
                          try {
                            BluetoothDevice d = result.getDevice();
                            String name =
                                result.getScanRecord() == null
                                    ? null
                                    : result.getScanRecord().getDeviceName();
                            if (name == null) name = d.getName();
                            nearby.put(
                                d.getAddress(),
                                new NearbyDevice(d.getAddress(), name, result.getRssi()));
                            state.nearby =
                                Collections.unmodifiableList(new ArrayList<>(nearby.values()));
                            changed();
                          } catch (SecurityException error) {
                            stopScan();
                            message("Bluetooth permission was removed.");
                          }
                        });
                  }

                  @Override
                  public void onScanFailed(int code) {
                    main.post(
                        () -> {
                          if (token != generation) return;
                          stopScan();
                          message("Scan could not start. Try again.");
                        });
                  }
                };
            scanner.startScan(
                Collections.singletonList(
                    new ScanFilter.Builder()
                        .setServiceUuid(new ParcelUuid(BraceletProtocol.SERVICE))
                        .build()),
                new ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build(),
                scanCallback);
            scanTimer =
                () -> {
                  if (token != generation) return;
                  stopScan();
                  message(
                      nearby.isEmpty()
                          ? "No bracelet found. Check power and try again."
                          : "Choose your bracelet.");
                };
            main.postDelayed(scanTimer, 10000);
          } catch (SecurityException | IllegalStateException error) {
            stopScan();
            message("Bluetooth scanning is unavailable. Check Bluetooth access.");
          }
        });
  }

  private void stopScan() {
    if (scanTimer != null) main.removeCallbacks(scanTimer);
    scanTimer = null;
    try {
      if (scanner != null && scanCallback != null) scanner.stopScan(scanCallback);
    } catch (SecurityException | IllegalStateException ignored) {
    }
    scanner = null;
    scanCallback = null;
    if ("Scanning".equals(state.connection)) state.connection = "Disconnected";
  }

  public void connect(String address) {
    run(
        () -> {
          if (closed) return;
          if (!permissions()) {
            message("Allow Bluetooth access to connect.");
            return;
          }
          if (!BluetoothAdapter.checkBluetoothAddress(address)) {
            message("Choose a bracelet from the scan results.");
            return;
          }
          recovery.select(address);
          skipRevision = false;
          connectionPrefs.edit().putString("address", address).apply();
          openConnection(address, false);
        });
  }

  private void openConnection(String address, boolean automatic) {
    stopScan();
    disposeConnection();
    state.reconnecting = automatic;
    state.connection = "Connecting";
    state.message = automatic ? "Reconnecting to your bracelet…" : "Reading your bracelet…";
    state.busy = true;
    changed();
    try {
      BluetoothAdapter adapter = adapter();
      if (adapter == null || !adapter.isEnabled()) {
        connectionLost("Turn on Bluetooth to connect.");
        return;
      }
      BluetoothDevice device = adapter.getRemoteDevice(address);
      final long token = generation;
      handshakeTimer = () -> {
        if (token == generation && !state.ready) connectionLost("Connection timed out. Scan again.");
      };
      main.postDelayed(handshakeTimer, 12000);
      gatt = device.connectGatt(context, false, callback, BluetoothDevice.TRANSPORT_LE);
      if (gatt == null) {
        connectionLost("The bracelet could not connect. Scan again.");
        return;
      }
      if (automatic && foreground && !serviceActive)
        context.startForegroundService(new Intent(context, BraceletService.class));
    } catch (SecurityException | IllegalArgumentException | IllegalStateException error) {
      fail("Check Bluetooth access and scan again.");
    }
  }

  public void disconnect() {
    run(
        () -> {
          recovery.select(null);
          connectionPrefs.edit().remove("address").apply();
          endConnection();
        });
  }

  private void endConnection() {
    cancelRetry();
    stopScan();
    if (state.prototype && gatt != null && state.ready) {
      stopping = true;
      state.busy = true;
      state.message = "Stopping the prototype…";
      changed();
      if (current == null) stopPrototype();
    } else {
      disposeConnection();
      message("Disconnected. Saved history is available.");
    }
  }

  public void close() {
    run(
        () -> {
          closed = true;
          endConnection();
        });
  }

  private void stopPrototype() {
    operations.clear();
    write(
        BraceletProtocol.INFO,
        new byte[] {0},
        3000,
        ignored -> {
          disposeConnection();
          message("Disconnected. Saved history is available.");
        });
  }

  private void message(String text) {
    state.message = text;
    changed();
  }

  private void fail(String text) {
    stopScan();
    disposeConnection();
    message(text);
  }

  void transportFailed(String text) {
    if (state.ready || state.reconnecting) connectionLost(text);
    else fail(text);
  }

  static boolean transientGattFailure(int status) {
    // Android also reports its generic native GATT error (0x85) for a lost link.
    return status == BluetoothGatt.GATT_FAILURE || status == 0x85
        || status == BluetoothGatt.GATT_CONNECTION_CONGESTED
        || status == BluetoothGatt.GATT_CONNECTION_TIMEOUT;
  }

  private void connectionLost(String text) {
    if (state.ready) recovery.lost(SystemClock.elapsedRealtime());
    disposeConnection();
    if (scheduleReconnect()) changed();
    else message(text);
  }

  private void disposeConnection() {
    generation++;
    cancelRetry();
    cancelPoll();
    revisionSubscribed = false;
    updates = new BraceletContinuity.EventUpdates();
    if (handshakeTimer != null) main.removeCallbacks(handshakeTimer);
    if (syncTimer != null) main.removeCallbacks(syncTimer);
    if (pendingTimer != null) main.removeCallbacks(pendingTimer);
    if (current != null) main.removeCallbacks(current.timeout);
    current = null;
    operations.clear();
    pending = null;
    relayQueue.clear();
    syncEvents.clear();
    syncSnapshot = null;
    BluetoothGatt previous = gatt;
    gatt = null;
    if (previous != null)
      try {
        previous.disconnect();
        previous.close();
      } catch (SecurityException ignored) {
      }
    chars.clear();
    nextRequest = 1;
    syncSupported = false;
    settingsSubscribed = false;
    relaySubscribed = false;
    stopping = false;
    state.connection = "Disconnected";
    state.ready = false;
    state.busy = false;
    state.relayEnabled = false;
    state.relaySupported = false;
    state.settingsSupported = false;
    state.settingsLoaded = false;
    state.prototype = false;
    state.info = null;
  }

  private boolean usable() {
    return state.ready && gatt != null && !stopping;
  }

  private boolean available() {
    if (!usable()) {
      message("Connect your bracelet first.");
      return false;
    }
    if (state.busy) {
      message("Wait for the current request to finish.");
      return false;
    }
    return true;
  }

  private long requestID() {
    if (nextRequest > 0xffffffffL) {
      fail("Reconnect before sending another request.");
      throw new IllegalStateException("Request IDs exhausted");
    }
    return nextRequest++;
  }

  private interface Complete {
    void accept(byte[] value);
  }

  private final class Operation {
    final int kind;
    final UUID uuid;
    final byte[] value;
    final long deadline;
    final Complete complete;
    Runnable timeout;

    Operation(int kind, UUID uuid, byte[] value, long deadline, Complete complete) {
      this.kind = kind;
      this.uuid = uuid;
      this.value = value;
      this.deadline = deadline;
      this.complete = complete;
    }
  }

  private void read(UUID uuid, long deadline, Complete done) {
    enqueue(new Operation(1, uuid, null, deadline, done));
  }

  private void write(UUID uuid, byte[] value, long deadline, Complete done) {
    enqueue(new Operation(2, uuid, value, deadline, done));
  }

  private void subscribe(UUID uuid, long deadline, Complete done) {
    enqueue(
        new Operation(3, uuid, BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE, deadline, done));
  }

  private void enqueue(Operation op) {
    operations.add(op);
    pump();
  }

  @SuppressWarnings("deprecation")
  private void pump() {
    if (current != null || gatt == null || operations.isEmpty()) return;
    Operation op = operations.remove();
    current = op;
    op.timeout =
        () -> {
          if (current != op) return;
          if (op.uuid.equals(BraceletProtocol.EVENT_REVISION)) {
            // A missing descriptor callback leaves the Android GATT channel busy.
            skipRevision = true;
            connectionLost("Reconnect to sync events.");
          } else transportFailed("No response. Reconnect.");
        };
    main.postDelayed(op.timeout, op.deadline);
    try {
      boolean started;
      BluetoothGattCharacteristic c = chars.get(op.uuid);
      if (c == null) {
        fail("Incompatible bracelet firmware.");
        return;
      }
      if (op.kind == 1) started = gatt.readCharacteristic(c);
      else if (op.kind == 2) {
        c.setWriteType(BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT);
        c.setValue(op.value);
        started = gatt.writeCharacteristic(c);
      } else {
        BluetoothGattDescriptor d = c.getDescriptor(BraceletProtocol.CCCD);
        if (d == null) {
          operationFailed("The bracelet notification descriptor is missing.", false);
          return;
        }
        started = gatt.setCharacteristicNotification(c, true);
        if (started) {
          d.setValue(op.value);
          started = gatt.writeDescriptor(d);
        }
      }
      if (!started) operationFailed("The Bluetooth request could not start. Reconnect to try again.", true);
    } catch (SecurityException error) {
      fail("Bluetooth access was interrupted. Reconnect to try again.");
    } catch (IllegalStateException error) {
      transportFailed("Bluetooth was interrupted. Reconnect to try again.");
    }
  }

  private void operationFailed(String message, boolean transientFailure) {
    if (current != null && current.uuid.equals(BraceletProtocol.EVENT_REVISION)) {
      main.removeCallbacks(current.timeout);
      current = null;
      becomeReady();
    } else if (transientFailure) transportFailed(message);
    else fail(message);
  }

  private void complete(int kind, UUID uuid, int status, byte[] value) {
    Operation op = current;
    if (op == null || op.kind != kind || !op.uuid.equals(uuid)) return;
    if (status != BluetoothGatt.GATT_SUCCESS) {
      operationFailed(
          "Bluetooth request failed (" + status + "). Allow pairing if requested, then reconnect.",
          transientGattFailure(status));
      return;
    }
    main.removeCallbacks(op.timeout);
    current = null;
    try {
      op.complete.accept(value);
      if (stopping && state.prototype && current == null) {
        stopPrototype();
        return;
      }
      pump();
      if (current == null && !state.busy) main.post(this::drainEventSync);
    } catch (IllegalArgumentException | IllegalStateException error) {
      fail(error.getMessage() == null ? "The bracelet returned invalid data." : error.getMessage());
    }
  }

  private boolean has(UUID uuid, int flags) {
    BluetoothGattCharacteristic c = chars.get(uuid);
    return c != null && (c.getProperties() & flags) == flags;
  }

  private void discovered() {
    BluetoothGattService service = gatt.getService(BraceletProtocol.SERVICE);
    if (service == null) {
      fail("This device does not provide the Smartify bracelet service.");
      return;
    }
    for (BluetoothGattCharacteristic c : service.getCharacteristics()) chars.put(c.getUuid(), c);
    int read = BluetoothGattCharacteristic.PROPERTY_READ,
        write = BluetoothGattCharacteristic.PROPERTY_WRITE,
        notify = BluetoothGattCharacteristic.PROPERTY_NOTIFY;
    if (chars.size() == 1 && has(BraceletProtocol.INFO, read | write)) {
      read(
          BraceletProtocol.INFO,
          3000,
          value -> {
            BraceletProtocol.prototypeState(value);
            state.prototype = true;
            becomeReady();
          });
      return;
    }
    if (!has(BraceletProtocol.INFO, read)
        || !has(BraceletProtocol.COMMAND, write)
        || !has(BraceletProtocol.RESULT, read | notify)) {
      fail("Update bracelet firmware.");
      return;
    }
    int syncCount =
        (chars.containsKey(BraceletProtocol.SYNC_CONTROL) ? 1 : 0)
            + (chars.containsKey(BraceletProtocol.SYNC_SNAPSHOT) ? 1 : 0)
            + (chars.containsKey(BraceletProtocol.SYNC_EVENT) ? 1 : 0);
    syncSupported =
        has(BraceletProtocol.SYNC_CONTROL, write)
            && has(BraceletProtocol.SYNC_SNAPSHOT, read)
            && has(BraceletProtocol.SYNC_EVENT, read);
    if (syncCount > 0 && !syncSupported) {
      fail("Event sync unavailable.");
      return;
    }
    int settingsCount =
        (chars.containsKey(BraceletProtocol.SETTINGS_CONTROL) ? 1 : 0)
            + (chars.containsKey(BraceletProtocol.SETTINGS_STATUS) ? 1 : 0)
            + (chars.containsKey(BraceletProtocol.SETTINGS_DATA) ? 1 : 0);
    state.settingsSupported =
        has(BraceletProtocol.SETTINGS_CONTROL, write)
            && has(BraceletProtocol.SETTINGS_STATUS, read | notify)
            && has(BraceletProtocol.SETTINGS_DATA, read);
    if (settingsCount > 0 && !state.settingsSupported) {
      fail("Alert settings unavailable.");
      return;
    }
    state.relaySupported = has(BraceletProtocol.RELAY, read | write | notify);
    if (chars.containsKey(BraceletProtocol.RELAY) && !state.relaySupported) {
      fail("Phone alerts unavailable.");
      return;
    }
    subscribe(
        BraceletProtocol.RESULT,
        3000,
        ignored ->
            read(
                BraceletProtocol.INFO,
                3000,
                value -> {
                  state.info = BraceletProtocol.deviceInfo(value);
                  state.deviceID = state.info.sourceID;
                  EventRepository.DeviceHistory h = repository.device(state.deviceID);
                  if (h != null) restoreHistory(h);
                  else {
                    state.events = Collections.emptyList();
                    state.lastSync = 0;
                    state.receiver = 0;
                    state.historyBreak = false;
                  }
                  if (syncSupported && !skipRevision && has(BraceletProtocol.EVENT_REVISION, notify))
                    subscribe(
                        BraceletProtocol.EVENT_REVISION,
                        3000,
                        ignoredRevision -> {
                          revisionSubscribed = true;
                          becomeReady();
                        });
                  else becomeReady();
                }));
  }

  private void becomeReady() {
    if (handshakeTimer != null) main.removeCallbacks(handshakeTimer);
    recovery.ready(syncSupported, SystemClock.elapsedRealtime());
    state.reconnecting = false;
    state.ready = true;
    state.connection = "Connected";
    state.busy = false;
    state.message =
        state.prototype
            ? "Prototype connected"
            : "Bracelet connected.";
    changed();
    if (syncSupported) refresh();
  }

  public void refresh() {
    run(
        () -> {
          if (usable() && syncSupported && state.busy) {
            updates.request();
            return;
          }
          if (!available()) return;
          if (state.prototype) {
            state.busy = true;
            read(
                BraceletProtocol.INFO,
                3000,
                value -> {
                  BraceletProtocol.prototypeState(value);
                  finish("Prototype refreshed.");
                });
            return;
          }
          cancelPoll();
          state.busy = true;
          state.message = "Syncing…";
          changed();
          read(
              BraceletProtocol.INFO,
              3000,
              value -> {
                BraceletProtocol.DeviceInfo fresh = BraceletProtocol.deviceInfo(value);
                BraceletProtocol.require(
                    state.info == null || fresh.sourceID == state.info.sourceID);
                state.info = fresh;
                if (!syncSupported) {
                  finish(
                      "Device information refreshed. This firmware does not support event sync.");
                  return;
                }
                syncID = requestID();
                syncCapturedAt = System.currentTimeMillis();
                syncEvents.clear();
                syncSnapshot = null;
                long token = generation;
                syncTimer =
                    () -> {
                      if (token == generation && state.busy)
                        transportFailed(
                            "Sync timed out. Your saved events are available. Reconnect to try"
                                + " again.");
                    };
                main.postDelayed(syncTimer, 20000);
                write(
                    BraceletProtocol.SYNC_CONTROL,
                    BraceletProtocol.syncControl(1, syncID, fresh.bootSession, 0),
                    3000,
                    ignored ->
                        read(
                            BraceletProtocol.SYNC_SNAPSHOT,
                            3000,
                            data -> {
                              syncSnapshot =
                                  BraceletProtocol.snapshot(data, syncID, fresh.bootSession);
                              nextEvent();
                            }));
              });
        });
  }

  private void nextEvent() {
    if (syncEvents.size() == syncSnapshot.count) {
      if (syncTimer != null) main.removeCallbacks(syncTimer);
      syncTimer = null;
      try {
        restoreHistory(repository.merge(state.deviceID, syncSnapshot, syncEvents, syncCapturedAt));
        updates.completed(syncSnapshot);
        recovery.syncCompleted();
        syncSnapshot = null;
        finish("Sync complete");
      } catch (IllegalStateException error) {
        syncSnapshot = null;
        finish(error.getMessage());
      }
      schedulePoll();
      return;
    }
    long sequence = syncSnapshot.oldest() + syncEvents.size();
    write(
        BraceletProtocol.SYNC_CONTROL,
        BraceletProtocol.syncControl(2, syncID, state.info.bootSession, sequence),
        3000,
        ignored ->
            read(
                BraceletProtocol.SYNC_EVENT,
                3000,
                value -> {
                  BraceletProtocol.WireEvent event = BraceletProtocol.event(value);
                  BraceletProtocol.require(event.sequence == sequence);
                  syncEvents.add(event);
                  nextEvent();
                }));
  }

  public void preview() {
    preview(false);
  }

  public void alarmPreview() {
    preview(true);
  }

  private void preview(boolean alarm) {
    run(
        () -> {
          if (!available()) return;
          if (alarm && (state.sourceMask & 8) == 0) {
            message("Smartify alarm vibrations are muted.");
            return;
          }
          if (state.prototype) {
            state.busy = true;
            state.message = "Sending prototype vibration…";
            changed();
            write(
                BraceletProtocol.INFO,
                new byte[] {2},
                3000,
                ignored -> finish("Request sent"));
            return;
          }
          if (state.info == null || !state.info.canPreview()) {
            message("Vibration test unavailable.");
            return;
          }
          if (alarm && !state.settingsSupported) {
            message("This firmware does not support Smartify alarm requests.");
            return;
          }
          long id = requestID();
          startPending(1, alarm ? 7 : 4, id, 3000, "Sending vibration request…");
          write(
              BraceletProtocol.COMMAND,
              BraceletProtocol.preview(id, alarm),
              3000,
              ignored -> {
                if (pending != null) {
                  pending.acknowledge();
                  finishPending();
                }
              });
        });
  }

  private static final class Pending extends BraceletProtocol.Confirmation {
    final int type;
    int expectedValue = -1;
    Object result;

    Pending(int type, int operation, long request) {
      super(operation, request, type == 2 ? 7 : type == 3 ? 5 : -2);
      this.type = type;
    }
  }

  private void startPending(int type, int operation, long id, long timeout, String message) {
    pending = new Pending(type, operation, id);
    state.busy = true;
    state.message = message;
    changed();
    Pending p = pending;
    pendingTimer =
        () -> {
          if (pending != p) return;
          pending = null;
          if (current != null) {
            transportFailed("No response. Reconnect.");
            return;
          }
          finish("No response.");
        };
    main.postDelayed(pendingTimer, timeout);
  }

  private void finishPending() {
    Pending p = pending;
    if (p == null || !p.complete()) return;
    if (pendingTimer != null) main.removeCallbacks(pendingTimer);
    pending = null;
    if (p.type == 1) finish(((BraceletProtocol.CommandResult) p.result).message());
    else if (p.type == 2) {
      if (p.status == 0) {
        BraceletProtocol.SettingsStatus settings = (BraceletProtocol.SettingsStatus) p.result;
        applySettings(settings);
        boolean matches =
            p.operation == 4
                ? (settings.callsAllowed ? 1 : 0) == p.expectedValue
                : settings.sourceMask == p.expectedValue;
        finish(
            matches
                ? "Bracelet alert settings saved."
                : "The bracelet kept a different setting. Refresh and try again.");
      } else
        finish(
            p.status == 3
                ? "The bracelet could not save this setting. Try again."
                : p.status == 5
                    ? "Pair your Android phone with the bracelet before saving settings."
                    : "The bracelet did not save this setting. Try again.");
    } else {
      BraceletProtocol.RelayStatus status = (BraceletProtocol.RelayStatus) p.result;
      state.relayEnabled = status.enabled;
      if (!status.enabled) relayQueue.clear();
      if (p.status == 0) {
        if (p.operation <= 2)
          finish(
              status.enabled != (p.operation == 1)
                  ? "The phone-alert setting was not confirmed. Try again."
                  : status.enabled
                      ? "Android phone alerts enabled for this connection."
                      : "Android phone alerts disabled.");
        else finish("Phone alert processed by the bracelet.");
      } else
        finish(
            p.status == 4
                ? "Pair your Android phone with the bracelet to enable phone alerts."
                : p.status == 3
                    ? "The bracelet could not save phone alerts. Try again."
                    : "The bracelet did not accept this phone-alert request.");
    }
  }

  private void finish(String message) {
    state.busy = false;
    state.message = message;
    changed();
    drainRelay();
    main.post(this::drainEventSync);
  }

  public void loadSettings() {
    run(
        () -> {
          if (!available()) return;
          if (!state.settingsSupported) {
            message("This firmware does not support bracelet alert settings.");
            return;
          }
          state.busy = true;
          changed();
          ensureSettings(() -> finish("Bracelet alert settings refreshed."));
        });
  }

  private void ensureSettings(Runnable done) {
    if (settingsSubscribed) {
      done.run();
      return;
    }
    subscribe(
        BraceletProtocol.SETTINGS_STATUS,
        20000,
        ignored ->
            read(
                BraceletProtocol.SETTINGS_STATUS,
                20000,
                value -> {
                  applySettings(BraceletProtocol.settingsStatus(value));
                  settingsSubscribed = true;
                  done.run();
                }));
  }

  private void applySettings(BraceletProtocol.SettingsStatus settings) {
    if (settings.status == 7) return;
    state.callsAllowed = settings.callsAllowed;
    state.sourceMask = settings.sourceMask;
    state.settingsLoaded = true;
  }

  public void setSourceMask(int mask) {
    if ((mask & ~15) != 0) return;
    setSetting(8, mask);
  }

  public void setCallsAllowed(boolean allowed) {
    run(
        () -> {
          if (!allowed) relayQueue.removeIf(item -> item[0] == 3 && item[1] == 1);
          setSetting(4, allowed ? 1 : 0);
        });
  }

  private void setSetting(int operation, int value) {
    run(
        () -> {
          if (!available()) return;
          if (!state.settingsSupported) {
            message("This firmware does not support bracelet alert settings.");
            return;
          }
          state.busy = true;
          state.message = "Reading bracelet alert settings…";
          changed();
          ensureSettings(
              () -> {
                long id = requestID();
                startPending(2, operation, id, 20000, "Saving bracelet alert settings…");
                pending.expectedValue = value;
                write(
                    BraceletProtocol.SETTINGS_CONTROL,
                    BraceletProtocol.settings(operation, id, value),
                    20000,
                    ignored -> {
                      if (pending != null) {
                        Pending writing = pending;
                        writing.acknowledge();
                        finishPending();
                        if (pending == writing)
                          read(
                              BraceletProtocol.SETTINGS_STATUS,
                              20000,
                              data -> receiveStatus(BraceletProtocol.SETTINGS_STATUS, data));
                      }
                    });
              });
        });
  }

  public void setRelayEnabled(boolean enabled) {
    run(
        () -> {
          if (!available()) return;
          if (!state.relaySupported) {
            message("Install firmware with the Android notification relay to use phone alerts.");
            return;
          }
          relayQueue.clear();
          state.busy = true;
          state.message = "Preparing Android phone alerts…";
          changed();
          Runnable send = () -> sendRelay(enabled ? 1 : 2, 0, 0);
          if (relaySubscribed) send.run();
          else
            subscribe(
                BraceletProtocol.RELAY,
                20000,
                ignored ->
                    read(
                        BraceletProtocol.RELAY,
                        20000,
                        value -> {
                          BraceletProtocol.relayStatus(value);
                          relaySubscribed = true;
                          send.run();
                        }));
        });
  }

  public void relayEvent(int kind, long uid) {
    run(
        () -> {
          if (!usable()
              || !state.relayEnabled
              || (kind == 1 && !state.callsAllowed)
              || (kind != 1 && kind != 2)
              || uid <= 0
              || uid > 0xffffffffL) return;
          if (!state.busy) {
            sendRelay(3, kind, uid);
            return;
          }
          for (long[] item : relayQueue) if (item[1] == kind && item[2] == uid) return;
          if (relayQueue.size() >= 32) return;
          long[] item = {3, kind, uid, SystemClock.elapsedRealtime()};
          if (kind == 1) relayQueue.addFirst(item);
          else relayQueue.addLast(item);
        });
  }

  public void removeRelayEvent(int kind, long uid) {
    run(
        () -> {
          if (!usable()
              || !state.relayEnabled
              || (kind != 1 && kind != 2)
              || uid <= 0
              || uid > 0xffffffffL) return;
          relayQueue.removeIf(item -> item[1] == kind && item[2] == uid);
          if (state.busy) {
            if (relayQueue.size() >= 32) relayQueue.removeLast();
            relayQueue.addFirst(new long[] {4, kind, uid, SystemClock.elapsedRealtime()});
            return;
          }
          sendRelay(4, kind, uid);
        });
  }

  private void drainRelay() {
    while (!state.busy && usable() && state.relayEnabled && !relayQueue.isEmpty()) {
      long[] item = relayQueue.remove();
      if (item[0] == 3
          && (SystemClock.elapsedRealtime() - item[3] >= 5000
              || (item[1] == 1 && !state.callsAllowed))) continue;
      sendRelay((int) item[0], (int) item[1], item[2]);
    }
  }

  private void sendRelay(int operation, int kind, long uid) {
    long id = requestID();
    byte[] packet = BraceletProtocol.relay(operation, id, kind, uid);
    startPending(
        3,
        operation,
        id,
        20000,
        operation <= 2 ? "Saving Android phone alerts…" : "Sending phone alert…");
    write(
        BraceletProtocol.RELAY,
        packet,
        20000,
        ignored -> {
          if (pending != null) {
            Pending writing = pending;
            writing.acknowledge();
            finishPending();
            if (pending == writing)
              read(
                  BraceletProtocol.RELAY,
                  20000,
                  value -> receiveStatus(BraceletProtocol.RELAY, value));
          }
        });
  }

  private void receiveStatus(UUID uuid, byte[] value) {
    if (uuid.equals(BraceletProtocol.EVENT_REVISION)) {
      if (!revisionSubscribed) return;
      try {
        BraceletProtocol.EventRevision revision = BraceletProtocol.eventRevision(value);
        if (state.info == null || revision.boot != state.info.bootSession) return;
        updates.changed(revision);
        drainEventSync();
      } catch (IllegalArgumentException error) {
        revisionSubscribed = false;
        schedulePoll();
      }
    } else if (uuid.equals(BraceletProtocol.RESULT)) {
      BraceletProtocol.CommandResult result = BraceletProtocol.commandResult(value);
      if (pending != null
          && pending.type == 1
          && pending.receive(result.operation, result.requestID, result.status)) {
        pending.result = result;
        finishPending();
      }
    } else if (uuid.equals(BraceletProtocol.SETTINGS_STATUS)) {
      BraceletProtocol.SettingsStatus result = BraceletProtocol.settingsStatus(value);
      if (pending != null
          && pending.type == 2
          && pending.receive(result.operation, result.requestID, result.status)) {
        pending.result = result;
        finishPending();
      } else if (pending == null) {
        applySettings(result);
        changed();
      }
    } else if (uuid.equals(BraceletProtocol.RELAY)) {
      BraceletProtocol.RelayStatus result = BraceletProtocol.relayStatus(value);
      if (pending != null
          && pending.type == 3
          && pending.receive(result.operation, result.requestID, result.status)) {
        pending.result = result;
        finishPending();
      }
    }
  }

  private final BluetoothGattCallback callback =
      new BluetoothGattCallback() {
        @Override
        public void onConnectionStateChange(BluetoothGatt source, int status, int connection) {
          main.post(
              () -> {
                if (source != gatt) return;
                if (status != BluetoothGatt.GATT_SUCCESS
                    || connection == BluetoothProfile.STATE_DISCONNECTED) {
                  connectionLost("Bracelet disconnected. Scan to reconnect.");
                  return;
                }
                if (connection == BluetoothProfile.STATE_CONNECTED)
                  try {
                    if (!source.discoverServices())
                      connectionLost("The bracelet services could not be read.");
                  } catch (SecurityException error) {
                    fail("Bluetooth access was removed.");
                  }
              });
        }

        @Override
        public void onServicesDiscovered(BluetoothGatt source, int status) {
          main.post(
              () -> {
                if (source != gatt) return;
                if (status != BluetoothGatt.GATT_SUCCESS) {
                  connectionLost("The bracelet services could not be read.");
                  return;
                }
                discovered();
              });
        }

        @Override
        public void onServiceChanged(BluetoothGatt source) {
          main.post(
              () -> {
                if (source == gatt)
                  connectionLost("The bracelet service changed. Reconnect to read its current state.");
              });
        }

        @Override
        public void onDescriptorWrite(
            BluetoothGatt source, BluetoothGattDescriptor descriptor, int status) {
          UUID id = descriptor.getCharacteristic().getUuid();
          main.post(
              () -> {
                if (source == gatt && descriptor.getUuid().equals(BraceletProtocol.CCCD))
                  complete(3, id, status, null);
              });
        }

        @Override
        public void onCharacteristicWrite(
            BluetoothGatt source, BluetoothGattCharacteristic characteristic, int status) {
          UUID id = characteristic.getUuid();
          main.post(
              () -> {
                if (source == gatt) complete(2, id, status, null);
              });
        }

        @SuppressWarnings("deprecation")
        @Override
        public void onCharacteristicRead(
            BluetoothGatt source, BluetoothGattCharacteristic characteristic, int status) {
          if (Build.VERSION.SDK_INT < 33)
            readCallback(source, characteristic, status, characteristic.getValue());
        }

        @Override
        public void onCharacteristicRead(
            BluetoothGatt source,
            BluetoothGattCharacteristic characteristic,
            byte[] value,
            int status) {
          readCallback(source, characteristic, status, value);
        }

        private void readCallback(
            BluetoothGatt source,
            BluetoothGattCharacteristic characteristic,
            int status,
            byte[] value) {
          UUID id = characteristic.getUuid();
          byte[] copy = value == null ? null : value.clone();
          main.post(
              () -> {
                if (source == gatt) complete(1, id, status, copy);
              });
        }

        @SuppressWarnings("deprecation")
        @Override
        public void onCharacteristicChanged(
            BluetoothGatt source, BluetoothGattCharacteristic characteristic) {
          if (Build.VERSION.SDK_INT < 33)
            notifyCallback(source, characteristic, characteristic.getValue());
        }

        @Override
        public void onCharacteristicChanged(
            BluetoothGatt source, BluetoothGattCharacteristic characteristic, byte[] value) {
          notifyCallback(source, characteristic, value);
        }

        private void notifyCallback(
            BluetoothGatt source, BluetoothGattCharacteristic characteristic, byte[] value) {
          UUID id = characteristic.getUuid();
          byte[] copy = value == null ? null : value.clone();
          main.post(
              () -> {
                if (source != gatt || !state.ready) return;
                try {
                  receiveStatus(id, copy);
                } catch (IllegalArgumentException error) {
                  fail(error.getMessage());
                }
              });
        }
      };
}
