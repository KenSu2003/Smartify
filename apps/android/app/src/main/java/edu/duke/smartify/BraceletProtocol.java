package edu.duke.smartify;

import java.util.UUID;

public final class BraceletProtocol {
  private BraceletProtocol() {}

  public static final UUID SERVICE = uuid(0),
      INFO = uuid(1),
      COMMAND = uuid(2),
      RESULT = uuid(3),
      SYNC_CONTROL = uuid(4),
      SYNC_SNAPSHOT = uuid(5),
      SYNC_EVENT = uuid(6),
      SETTINGS_CONTROL = uuid(9),
      SETTINGS_STATUS = uuid(10),
      SETTINGS_DATA = uuid(11),
      RELAY = uuid(12),
      EVENT_REVISION = uuid(15);
  public static final UUID CCCD = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb");

  public static UUID uuid(int suffix) {
    return UUID.fromString(
        String.format(java.util.Locale.ROOT, "19B200%02X-E8F2-537E-4F6C-D104768A1214", suffix));
  }

  static void require(boolean value) {
    if (!value)
      throw new IllegalArgumentException(
          "The bracelet returned invalid data. Reconnect to try again.");
  }

  static void packet(byte[] b) {
    require(b != null && b.length == 20 && u8(b, 0) == 1);
  }

  static int u8(byte[] b, int at) {
    return b[at] & 255;
  }

  static long read(byte[] b, int at, int count) {
    long n = 0;
    for (int i = 0; i < count; i++) n |= ((long) u8(b, at + i)) << (8 * i);
    return n;
  }

  static void put(byte[] b, int at, long n, int count) {
    for (int i = 0; i < count; i++) b[at + i] = (byte) (n >>> (8 * i));
  }

  static void zeros(byte[] b, int first) {
    for (int i = first; i < b.length; i++) require(b[i] == 0);
  }

  static void id(long value) {
    require(value > 0 && value <= 0xffffffffL);
  }

  static byte[] control(int op, long request) {
    id(request);
    byte[] b = new byte[20];
    b[0] = 1;
    b[1] = (byte) op;
    put(b, 2, request, 4);
    return b;
  }

  public static class Confirmation {
    public final int operation;
    public final long requestID;
    private final int pendingStatus;
    private boolean acknowledged;
    public int status = -1;

    public Confirmation(int operation, long request, int pendingStatus) {
      id(request);
      this.operation = operation;
      requestID = request;
      this.pendingStatus = pendingStatus;
    }

    public void acknowledge() {
      acknowledged = true;
    }

    public boolean receive(int operation, long request, int status) {
      if (this.operation != operation || requestID != request || status < 0) return false;
      if (this.status >= 0 && this.status != pendingStatus && status == pendingStatus) return false;
      this.status = status;
      return true;
    }

    public boolean complete() {
      return acknowledged && status >= 0 && status != pendingStatus;
    }
  }

  public static final class DeviceInfo {
    public final long sourceID, bootSession;
    public final int capabilities, patternVersion, mode;

    public DeviceInfo(long source, long boot, int caps, int pattern, int mode) {
      sourceID = source;
      bootSession = boot;
      capabilities = caps;
      patternVersion = pattern;
      this.mode = mode;
    }

    public boolean canPreview() {
      return (capabilities & 2) != 0 && (mode == 2 || mode == 4);
    }

    public String sourceLabel() {
      return String.format(java.util.Locale.ROOT, "%08x", sourceID);
    }

    public String modeLabel() {
      return new String[] {"Unknown", "Normal", "Setup", "Recovering", "Phone alerts"}[mode];
    }
  }

  public static DeviceInfo deviceInfo(byte[] b) {
    packet(b);
    require(u8(b, 1) == 3 && b[18] == 0 && b[19] == 0);
    long source = read(b, 2, 4), boot = read(b, 6, 8);
    int caps = (int) read(b, 14, 2), pattern = u8(b, 16), mode = u8(b, 17);
    require(
        source != 0
            && boot != 0
            && (caps & ~7) == 0
            && (pattern >= 1 && pattern <= 3)
            && mode >= 1
            && mode <= 4);
    return new DeviceInfo(source, boot, caps, pattern, mode);
  }

  public static int prototypeState(byte[] b) {
    require(b != null && b.length > 0 && b.length <= 8);
    boolean digits = true;
    for (byte c : b) if (c < '0' || c > '9') digits = false;
    int n = -1;
    if (digits) {
      n = 0;
      for (byte c : b) n = n * 10 + c - '0';
    } else if (b.length == 1 || (b.length == 2 && b[1] == 0)) n = u8(b, 0);
    require(n >= 0 && n <= 3);
    return n;
  }

  public static byte[] preview(long request, boolean alarm) {
    byte[] b = control(alarm ? 7 : 4, request);
    b[10] = 2;
    return b;
  }

  public static byte[] preview(long request, boolean alarm, DeviceInfo device, int pattern) {
    require(
        device != null
            && pattern >= 1
            && pattern <= 3
            && (device.patternVersion == 2
                || device.patternVersion == 3
                || (device.patternVersion == 1 && pattern == 2)));
    byte[] b = preview(request, alarm);
    b[10] = (byte) pattern;
    return b;
  }

  public static final class CommandResult {
    public final int operation, status;
    public final long requestID;

    CommandResult(int op, long id, int status) {
      operation = op;
      requestID = id;
      this.status = status;
    }

    public String message() {
      return new String[] {
            "Request accepted. Feel your bracelet for the vibration.",
            "The bracelet rejected this request.",
            "The bracelet state changed. Reconnect to refresh it.",
            "The bracelet is vibrating. Try again when it finishes.",
            "The bracelet clock is not synchronized.",
            "The bracelet reported a storage error.",
            "The bracelet firmware does not support this request."
          }
          [status];
    }
  }

  public static CommandResult commandResult(byte[] b) {
    packet(b);
    require(u8(b, 1) >= 1 && u8(b, 1) <= 7 && u8(b, 6) <= 6 && u8(b, 7) <= 1);
    long n = read(b, 2, 4);
    id(n);
    return new CommandResult(u8(b, 1), n, u8(b, 6));
  }

  public static byte[] syncControl(int operation, long request, long boot, long sequence) {
    require(
        (operation == 1 && sequence == 0)
            || (operation == 2 && sequence > 0 && sequence <= 0xffffffffL));
    require(boot != 0);
    byte[] b = control(operation, request);
    put(b, 6, boot, 8);
    put(b, 14, sequence, 4);
    return b;
  }

  static final class EventRevision {
    final int receiver;
    final long boot, newest;

    EventRevision(int receiver, long boot, long newest) {
      this.receiver = receiver;
      this.boot = boot;
      this.newest = newest;
    }

    boolean coveredBy(SyncSnapshot snapshot) {
      return snapshot != null && boot == snapshot.boot
          && (newest < snapshot.newest || (newest == snapshot.newest && receiver == snapshot.receiver));
    }
  }

  static EventRevision eventRevision(byte[] b) {
    packet(b);
    long boot = read(b, 4, 8);
    require(u8(b, 1) <= 3 && b[2] == 0 && b[3] == 0 && boot != 0);
    zeros(b, 16);
    return new EventRevision(u8(b, 1), boot, read(b, 12, 4));
  }

  public static final class SyncSnapshot {
    public final int receiver, count, flags;
    public final long requestID, boot, newest;

    public SyncSnapshot(int receiver, long request, long boot, int count, int flags, long newest) {
      this.receiver = receiver;
      requestID = request;
      this.boot = boot;
      this.count = count;
      this.flags = flags;
      this.newest = newest;
    }

    public long oldest() {
      return count == 0 ? 0 : newest - count + 1;
    }
  }

  public static SyncSnapshot snapshot(byte[] b, long request, long boot) {
    packet(b);
    id(request);
    require(
        boot != 0
            && read(b, 2, 4) == request
            && read(b, 6, 8) == boot
            && u8(b, 1) <= 3
            && u8(b, 14) <= 32
            && (u8(b, 15) & ~3) == 0);
    int count = u8(b, 14);
    long newest = read(b, 16, 4);
    require(count == 0 ? newest == 0 : newest >= count);
    return new SyncSnapshot(u8(b, 1), request, boot, count, u8(b, 15), newest);
  }

  public static final class WireEvent {
    public final long sequence, source, ageSeconds, sourceEventID;
    public final int kind, outcome;

    public WireEvent(long sequence, long source, long age, long eventID, int kind, int outcome) {
      this.sequence = sequence;
      this.source = source;
      ageSeconds = age;
      sourceEventID = eventID;
      this.kind = kind;
      this.outcome = outcome;
    }
  }

  public static WireEvent event(byte[] b) {
    packet(b);
    require(u8(b, 1) >= 1 && u8(b, 1) <= 3 && u8(b, 2) <= 2 && b[3] == 0);
    long sequence = read(b, 4, 4), source = read(b, 8, 4), event = read(b, 16, 4);
    id(sequence);
    id(source);
    id(event);
    return new WireEvent(sequence, source, read(b, 12, 4), event, u8(b, 1), u8(b, 2));
  }

  public static byte[] settings(int operation, long request, int value) {
    require(
        (operation == 4 && (value == 0 || value == 1)) || (operation == 8 && (value & ~15) == 0));
    byte[] b = control(operation, request);
    b[6] = (byte) value;
    return b;
  }

  public static final class SettingsStatus {
    public final int operation, status, sourceMask;
    public final long requestID;
    public final boolean callsAllowed;

    SettingsStatus(int op, long id, int status, boolean calls, int mask) {
      operation = op;
      requestID = id;
      this.status = status;
      callsAllowed = calls;
      sourceMask = mask;
    }
  }

  public static SettingsStatus settingsStatus(byte[] b) {
    packet(b);
    int op = u8(b, 1);
    long n = read(b, 2, 4);
    require(
        op <= 8
            && (op == 0 ? n == 0 : n != 0)
            && u8(b, 6) <= 7
            && u8(b, 7) <= 1
            && u8(b, 8) <= 4
            && u8(b, 9) <= 16
            && (u8(b, 18) & ~15) == 0
            && b[19] == 0);
    return new SettingsStatus(op, n, u8(b, 6), b[7] == 1, u8(b, 18));
  }

  public static byte[] relay(int operation, long request, int kind, long uid) {
    require(operation >= 1 && operation <= 4);
    byte[] b = control(operation, request);
    if (operation >= 3) {
      require(kind == 1 || kind == 2);
      id(uid);
      b[6] = (byte) kind;
      put(b, 7, uid, 4);
    } else require(kind == 0 && uid == 0);
    return b;
  }

  public static final class RelayStatus {
    public final int operation, status;
    public final long requestID, accepted, suppressed;
    public final boolean enabled;

    RelayStatus(int op, long request, int status, boolean enabled, long accepted, long suppressed) {
      operation = op;
      requestID = request;
      this.status = status;
      this.enabled = enabled;
      this.accepted = accepted;
      this.suppressed = suppressed;
    }
  }

  public static RelayStatus relayStatus(byte[] b) {
    packet(b);
    int op = u8(b, 1);
    long n = read(b, 2, 4);
    require(op <= 4 && (op == 0 ? n == 0 : n != 0) && u8(b, 6) <= 6 && u8(b, 7) <= 1);
    zeros(b, 16);
    return new RelayStatus(op, n, u8(b, 6), b[7] == 1, read(b, 8, 4), read(b, 12, 4));
  }

  public static String receiverLabel(int value) {
    return value >= 0 && value < 4
        ? new String[] {
              "Sensor receiver unavailable",
              "Restarting receiver",
              "Listening for alerts",
              "Receiver offline"
            }
            [value]
        : "Status unavailable";
  }
}
