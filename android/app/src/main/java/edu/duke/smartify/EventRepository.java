package edu.duke.smartify;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.util.ArrayList;
import java.util.Base64;
import java.util.Collections;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/** Commits complete snapshots. Corrupt saved data stays intact for recovery. */
public final class EventRepository {
  interface Storage {
    String load();

    boolean save(String value);
  }

  private final Storage storage;
  private List<DeviceHistory> devices = new ArrayList<>();
  private String loadError;

  EventRepository(Storage storage) {
    this.storage = storage;
    try {
      String value = storage.load();
      if (value != null) devices = decode(value);
    } catch (Exception error) {
      loadError = "Saved history could not be read. The original data has been preserved.";
    }
  }

  public synchronized String loadError() {
    return loadError;
  }

  public synchronized DeviceHistory latest() {
    return devices.isEmpty() ? null : devices.get(0);
  }

  public synchronized DeviceHistory device(long id) {
    for (DeviceHistory d : devices) if (d.deviceID == id) return d;
    return null;
  }

  public static final class Event {
    public final long braceletID, boot, sequence, source, sourceEventID, occurredAt;
    public final int kind, outcome;

    Event(
        long bracelet,
        long boot,
        long sequence,
        long source,
        long eventID,
        int kind,
        int outcome,
        long occurredAt) {
      braceletID = bracelet;
      this.boot = boot;
      this.sequence = sequence;
      this.source = source;
      sourceEventID = eventID;
      this.kind = kind;
      this.outcome = outcome;
      this.occurredAt = occurredAt;
    }

    public String kindLabel() {
      return new String[] {"Unknown", "Doorbell", "Fire alarm", "Sound detected"}[kind];
    }

    public String outcomeLabel() {
      return new String[] {"Received", "Vibration requested", "Interrupted"}[outcome];
    }

    String key() {
      return Long.toUnsignedString(boot) + ":" + sequence;
    }
  }

  public static final class DeviceHistory {
    public final long deviceID, boot, newest, lastSync;
    public final int receiver;
    public final boolean historyBreak;
    public final List<Event> events;

    DeviceHistory(
        long device,
        long boot,
        long newest,
        long time,
        int receiver,
        boolean gap,
        List<Event> events) {
      deviceID = device;
      this.boot = boot;
      this.newest = newest;
      lastSync = time;
      this.receiver = receiver;
      historyBreak = gap;
      this.events = Collections.unmodifiableList(new ArrayList<>(events));
    }
  }

  public synchronized DeviceHistory merge(
      long source,
      BraceletProtocol.SyncSnapshot snapshot,
      List<BraceletProtocol.WireEvent> events,
      long capturedAt) {
    if (loadError != null) throw new IllegalStateException(loadError);
    BraceletProtocol.id(source);
    BraceletProtocol.require(
        snapshot.boot != 0
            && snapshot.count >= 0
            && snapshot.count <= 32
            && snapshot.receiver >= 0
            && snapshot.receiver <= 3
            && (snapshot.flags & ~3) == 0
            && capturedAt > 0
            && events.size() == snapshot.count);
    BraceletProtocol.require(
        snapshot.count == 0
            ? snapshot.newest == 0
            : snapshot.newest >= snapshot.count && snapshot.newest <= 0xffffffffL);
    DeviceHistory previous = device(source);
    if (previous != null && previous.boot == snapshot.boot)
      BraceletProtocol.require(previous.newest <= snapshot.newest);
    Map<String, Event> saved = new LinkedHashMap<>();
    if (previous != null) for (Event e : previous.events) saved.put(e.key(), e);
    List<Event> added = new ArrayList<>();
    for (int index = 0; index < events.size(); index++) {
      BraceletProtocol.WireEvent e = events.get(index);
      BraceletProtocol.require(
          e.sequence == snapshot.oldest() + index
              && e.kind >= 1
              && e.kind <= 3
              && e.outcome >= 0
              && e.outcome <= 2
              && e.ageSeconds >= 0
              && e.ageSeconds <= 0xffffffffL);
      BraceletProtocol.id(e.source);
      BraceletProtocol.id(e.sourceEventID);
      Event item =
          new Event(
              source,
              snapshot.boot,
              e.sequence,
              e.source,
              e.sourceEventID,
              e.kind,
              e.outcome,
              capturedAt - e.ageSeconds * 1000L);
      Event existing = saved.get(item.key());
      if (existing != null)
        BraceletProtocol.require(
            existing.source == item.source
                && existing.sourceEventID == item.sourceEventID
                && existing.kind == item.kind
                && existing.outcome == item.outcome);
      else added.add(0, item);
    }
    added.addAll(saved.values());
    if (added.size() > 200) added = new ArrayList<>(added.subList(0, 200));
    boolean reboot = previous != null && previous.boot != snapshot.boot;
    boolean missed =
        previous != null && !reboot
            ? snapshot.oldest() > previous.newest + 1
            : snapshot.oldest() > 1;
    DeviceHistory next =
        new DeviceHistory(
            source,
            snapshot.boot,
            snapshot.newest,
            capturedAt,
            snapshot.receiver,
            (previous != null && previous.historyBreak)
                || reboot
                || missed
                || (snapshot.flags & 2) != 0,
            added);
    List<DeviceHistory> nextDevices = new ArrayList<>();
    nextDevices.add(next);
    for (DeviceHistory d : devices)
      if (d.deviceID != source && nextDevices.size() < 8) nextDevices.add(d);
    if (!storage.save(encode(nextDevices)))
      throw new IllegalStateException(
          "New events could not be saved. Your previous history is available.");
    devices = nextDevices;
    return next;
  }

  private static String encode(List<DeviceHistory> list) {
    try {
      ByteArrayOutputStream buffer = new ByteArrayOutputStream();
      DataOutputStream out = new DataOutputStream(buffer);
      out.writeInt(1);
      out.writeInt(list.size());
      for (DeviceHistory d : list) {
        out.writeLong(d.deviceID);
        out.writeLong(d.boot);
        out.writeLong(d.newest);
        out.writeLong(d.lastSync);
        out.writeInt(d.receiver);
        out.writeBoolean(d.historyBreak);
        out.writeInt(d.events.size());
        for (Event e : d.events) {
          out.writeLong(e.boot);
          out.writeLong(e.sequence);
          out.writeLong(e.source);
          out.writeLong(e.sourceEventID);
          out.writeInt(e.kind);
          out.writeInt(e.outcome);
          out.writeLong(e.occurredAt);
        }
      }
      out.flush();
      return Base64.getEncoder().encodeToString(buffer.toByteArray());
    } catch (Exception error) {
      throw new IllegalStateException("New events could not be encoded.", error);
    }
  }

  private static List<DeviceHistory> decode(String value) throws Exception {
    BraceletProtocol.require(value.length() <= 2_000_000);
    DataInputStream in =
        new DataInputStream(new ByteArrayInputStream(Base64.getDecoder().decode(value)));
    BraceletProtocol.require(in.readInt() == 1);
    int count = in.readInt();
    BraceletProtocol.require(count >= 0 && count <= 8);
    List<DeviceHistory> list = new ArrayList<>();
    Set<Long> deviceIDs = new HashSet<>();
    for (int i = 0; i < count; i++) {
      long device = in.readLong(),
          boot = in.readLong(),
          newest = in.readLong(),
          time = in.readLong();
      int receiver = in.readInt();
      boolean gap = in.readBoolean();
      int size = in.readInt();
      BraceletProtocol.id(device);
      BraceletProtocol.require(
          deviceIDs.add(device)
              && boot != 0
              && newest >= 0
              && newest <= 0xffffffffL
              && time > 0
              && receiver >= 0
              && receiver <= 3
              && size >= 0
              && size <= 200);
      List<Event> events = new ArrayList<>();
      Set<String> keys = new HashSet<>();
      for (int j = 0; j < size; j++) {
        Event e =
            new Event(
                device,
                in.readLong(),
                in.readLong(),
                in.readLong(),
                in.readLong(),
                in.readInt(),
                in.readInt(),
                in.readLong());
        BraceletProtocol.id(e.sequence);
        BraceletProtocol.id(e.source);
        BraceletProtocol.id(e.sourceEventID);
        BraceletProtocol.require(
            e.boot != 0
                && e.kind >= 1
                && e.kind <= 3
                && e.outcome >= 0
                && e.outcome <= 2
                && keys.add(e.key()));
        events.add(e);
      }
      list.add(new DeviceHistory(device, boot, newest, time, receiver, gap, events));
    }
    BraceletProtocol.require(in.available() == 0);
    return list;
  }
}
