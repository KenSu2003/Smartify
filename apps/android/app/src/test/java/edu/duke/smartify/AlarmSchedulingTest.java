package edu.duke.smartify;

import static org.junit.Assert.*;

import org.junit.Test;

public class AlarmSchedulingTest {
  private final AlarmScheduler.Entry entry =
      new AlarmScheduler.Entry(12, 7, 30, "Morning", true, false);

  @Test
  public void scheduledRequiresConfirmedRegistrationAndAvailableDelivery() {
    AlarmScheduler.Access allowed = new AlarmScheduler.Access(true, true, true);
    assertEquals("Not scheduled", allowed.status(entry));
    entry.scheduledAt = 123;
    assertEquals("Scheduled", allowed.status(entry));
    assertEquals("Allow exact alarms", new AlarmScheduler.Access(false, true, true).status(entry));
    assertEquals("Allow notifications", new AlarmScheduler.Access(true, false, true).status(entry));
    assertEquals("Enable alarm notifications", new AlarmScheduler.Access(true, true, false).status(entry));
    entry.enabled = false;
    assertEquals("Off", new AlarmScheduler.Access(false, false, false).status(entry));
  }
}
