package edu.duke.smartify;

import static org.junit.Assert.*;

import org.junit.Test;

public class NotificationPolicyTest {
  @Test
  public void filtersOwnSummaryOldAndMutedWithoutReplaying() {
    NotificationPolicy p = new NotificationPolicy("own");
    p.setMasterEnabled(true);
    p.beginSession(1000);
    assertEquals(0, p.accept("own", "a", 2, 1001, false));
    assertEquals(0, p.accept("mail", "b", 2, 999, false));
    assertEquals(0, p.accept("mail", "c", 2, 1001, true));
    p.setAppAllowed("mail", false);
    assertEquals(0, p.accept("mail", "d", 2, 1001, false));
    p.setAppAllowed("mail", true);
    assertEquals(0, p.accept("mail", "d", 2, 1001, false));
    long uid = p.accept("mail", "e", 2, 1001, false);
    assertTrue(uid > 0);
    assertEquals(0, p.accept("mail", "e", 2, 1002, false));
    assertEquals(uid, p.removed("e"));
    assertEquals(0, p.removed("e"));
  }

  @Test
  public void callsUseIndependentRuleAndReconnectDoesNotReplay() {
    NotificationPolicy p = new NotificationPolicy("own");
    p.setMasterEnabled(true);
    p.beginSession(1000);
    p.setAppAllowed("phone", false);
    assertTrue(p.accept("phone", "call", 1, 1001, false) > 0);
    p.setCallsAllowed(false);
    assertEquals(0, p.accept("phone", "call2", 1, 1001, false));
    p.endSession();
    assertEquals(0, p.accept("mail", "n", 2, 2000, false));
    p.beginSession(3000);
    assertEquals(0, p.accept("mail", "n", 2, 2000, false));
  }

  @Test
  public void boundsLiveDedupAndNeverEvictsIntoReplay() {
    NotificationPolicy p = new NotificationPolicy("own");
    p.setMasterEnabled(true);
    p.beginSession(1);
    long first = p.accept("mail", "first", 2, 2, false);
    assertTrue(first > 0);
    for (int i = 0; i < 5000; i++) p.accept("mail", "key" + i, 2, 2, false);
    assertEquals(0, p.accept("mail", "first", 2, 2, false));
  }

  @Test
  public void reusedNotificationKeyNeedsRemovalAndANewerPostTime() {
    NotificationPolicy p = new NotificationPolicy("own");
    p.setMasterEnabled(true);
    p.beginSession(1000);
    long first = p.accept("phone", "call", 1, 1001, false);
    assertTrue(first > 0);
    assertEquals(0, p.accept("phone", "call", 1, 1002, false));
    assertEquals(first, p.removed("call"));
    assertEquals(0, p.accept("phone", "call", 1, 1001, false));
    long second = p.accept("phone", "call", 1, 1003, false);
    assertTrue(second > first);
    assertEquals(second, p.removed("call"));
    assertEquals(0, p.removed("call"));
  }

  @Test
  public void mutingDoesNotTurnAnUpdateIntoANewNotification() {
    NotificationPolicy p = new NotificationPolicy("own");
    p.setMasterEnabled(true);
    p.beginSession(1000);
    long uid = p.accept("mail", "message", 2, 1001, false);
    assertTrue(uid > 0);
    assertEquals(uid, p.suppress("message"));
    assertEquals(0, p.accept("mail", "message", 2, 1002, false));
    assertEquals(0, p.removed("message"));
    assertTrue(p.accept("mail", "message", 2, 1003, false) > uid);
  }

  @Test
  public void removedNotificationsDoNotExhaustALongRunningSession() {
    NotificationPolicy p = new NotificationPolicy("own");
    p.setMasterEnabled(true);
    p.beginSession(1);
    for (int i = 0; i < 5000; i++) {
      String key = "completed" + i;
      long uid = p.accept("mail", key, 2, i + 2, false);
      assertTrue("New notification " + i + " must remain eligible", uid > 0);
      assertEquals(uid, p.removed(key));
    }
    for (int i = 0; i < 2048; i++) {
      assertTrue(p.accept("mail", "active" + i, 2, i + 10000, false) > 0);
    }
    assertEquals(0, p.accept("mail", "overflow", 2, 20000, false));
    assertEquals(0, p.accept("mail", "active0", 2, 20001, false));
  }

  @Test
  public void pressureRecyclesTheOldestRemovedKeyAndRejectsItsStalePost() {
    NotificationPolicy p = new NotificationPolicy("own");
    p.setMasterEnabled(true);
    p.beginSession(1);
    long active = p.accept("mail", "active", 2, 2, false);
    long old = p.accept("mail", "older", 2, 10, false);
    long newer = p.accept("mail", "newer", 2, 20, false);
    p.removed("newer");
    p.removed("older");
    for (int i = 0; i < 2045; i++) {
      assertTrue(p.accept("mail", "active" + i, 2, i + 30, false) > 0);
    }
    assertTrue(p.accept("mail", "delayed", 2, 15, false) > newer);
    assertEquals(0, p.accept("mail", "older", 2, 10, false));
    assertEquals(0, p.accept("mail", "active", 2, 10000, false));
    assertEquals(active, p.removed("active"));
    assertTrue(p.accept("mail", "older", 2, 10001, false) > old);
    assertEquals(0, p.accept("mail", "newer", 2, 20, false));
  }
}
