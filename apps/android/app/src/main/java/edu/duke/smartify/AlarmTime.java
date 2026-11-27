package edu.duke.smartify;

import java.time.*;

public final class AlarmTime {
  private AlarmTime() {}

  public static long next(int hour, int minute, long now, ZoneId zone) {
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59)
      throw new IllegalArgumentException("Choose a valid time.");
    ZonedDateTime current = Instant.ofEpochMilli(now).atZone(zone);
    LocalDate date = current.toLocalDate();
    ZonedDateTime next = date.atTime(hour, minute).atZone(zone);
    if (!next.toInstant().isAfter(current.toInstant()))
      next = date.plusDays(1).atTime(hour, minute).atZone(zone);
    return next.toInstant().toEpochMilli();
  }
}
