package edu.duke.smartify;

import static org.junit.Assert.*;

import java.util.List;
import org.junit.Test;

public class EventRepositoryTest {
  private static final class Memory implements EventRepository.Storage {
    String data;
    boolean fail;

    public String load() {
      return data;
    }

    public boolean save(String value) {
      if (fail) return false;
      data = value;
      return true;
    }
  }

  private BraceletProtocol.SyncSnapshot snapshot(long boot, long newest, int count) {
    return new BraceletProtocol.SyncSnapshot(2, 1, boot, count, 0, newest);
  }

  private BraceletProtocol.WireEvent event(long sequence, int kind) {
    return new BraceletProtocol.WireEvent(sequence, 7, 10, sequence, kind, 1);
  }

  @Test
  public void repeatSyncKeepsOriginalEstimatedTimeAndRestartKeepsHistory() {
    Memory disk = new Memory();
    EventRepository r = new EventRepository(disk);
    r.merge(42, snapshot(1, 1, 1), List.of(event(1, 1)), 100000);
    r.merge(42, snapshot(1, 1, 1), List.of(event(1, 1)), 200000);
    assertEquals(90000, r.latest().events.get(0).occurredAt);
    r.merge(42, snapshot(2, 1, 1), List.of(event(1, 2)), 300000);
    assertTrue(r.latest().historyBreak);
    assertEquals(2, r.latest().events.size());
    assertEquals(2, new EventRepository(disk).latest().events.size());
  }

  @Test
  public void conflictAndDiskFailurePreserveLastCompleteSnapshot() {
    Memory disk = new Memory();
    EventRepository r = new EventRepository(disk);
    r.merge(42, snapshot(1, 1, 1), List.of(event(1, 1)), 100000);
    assertThrows(
        IllegalArgumentException.class,
        () -> r.merge(42, snapshot(1, 1, 1), List.of(event(1, 2)), 200000));
    disk.fail = true;
    assertThrows(
        IllegalStateException.class,
        () -> r.merge(42, snapshot(1, 2, 1), List.of(event(2, 1)), 200000));
    assertEquals(100000, r.latest().lastSync);
    assertEquals(1, r.latest().events.size());
  }

  @Test
  public void corruptHistoryCannotBeOverwritten() {
    Memory disk = new Memory();
    disk.data = "corrupt";
    EventRepository r = new EventRepository(disk);
    assertNotNull(r.loadError());
    assertThrows(
        IllegalStateException.class,
        () -> r.merge(42, snapshot(1, 1, 1), List.of(event(1, 1)), 100000));
    assertEquals("corrupt", disk.data);
  }
}
