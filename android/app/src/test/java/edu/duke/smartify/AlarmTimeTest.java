package edu.duke.smartify;

import static org.junit.Assert.*;

import java.time.*;
import org.junit.Test;

public class AlarmTimeTest {
  @Test
  public void passedTimeUsesTomorrow() {
    ZoneId z = ZoneId.of("America/New_York");
    long now = ZonedDateTime.of(2026, 10, 21, 10, 0, 0, 0, z).toInstant().toEpochMilli();
    assertEquals(
        ZonedDateTime.of(2026, 10, 22, 7, 30, 0, 0, z).toInstant().toEpochMilli(),
        AlarmTime.next(7, 30, now, z));
  }

  @Test
  public void springGapMovesToValidTime() {
    ZoneId z = ZoneId.of("America/New_York");
    long now = ZonedDateTime.of(2027, 3, 13, 23, 0, 0, 0, z).toInstant().toEpochMilli();
    assertEquals(
        ZonedDateTime.of(2027, 3, 14, 3, 30, 0, 0, z).toInstant().toEpochMilli(),
        AlarmTime.next(2, 30, now, z));
  }

  @Test
  public void futureTimeStaysToday() {
    ZoneId z = ZoneId.of("UTC");
    long now = Instant.parse("2026-10-21T06:00:00Z").toEpochMilli();
    assertEquals(
        Instant.parse("2026-10-21T07:00:00Z").toEpochMilli(), AlarmTime.next(7, 0, now, z));
  }

  @Test(expected = IllegalArgumentException.class)
  public void rejectsInvalidHour() {
    AlarmTime.next(24, 0, 0, ZoneId.of("UTC"));
  }
}
