package edu.duke.smartify;

import static org.junit.Assert.*;

import java.util.Arrays;
import org.junit.Test;

public class BraceletContinuityTest {
  @Test
  public void recoveryRequiresSelectionAndPermissionAndStopsAfterFiveAttempts() {
    BraceletContinuity.Recovery recovery = new BraceletContinuity.Recovery(null);
    assertEquals(-1, recovery.nextDelayMillis(true));
    recovery.select("AA:BB:CC:DD:EE:FF");
    assertEquals(-1, recovery.nextDelayMillis(false));
    for (long delay : new long[] {1000, 2000, 4000, 8000, 16000})
      assertEquals(delay, recovery.nextDelayMillis(true));
    assertEquals(-1, recovery.nextDelayMillis(true));
    recovery.resetAttempts();
    assertEquals(1000, recovery.nextDelayMillis(true));
    recovery.select(null);
    recovery.resetAttempts();
    assertNull(recovery.address());
    assertEquals(-1, recovery.nextDelayMillis(true));
  }

  @Test
  public void repeatedHandshakesWithoutCompletedSyncExhaustRecovery() {
    BraceletContinuity.Recovery recovery = new BraceletContinuity.Recovery("AA:BB:CC:DD:EE:FF");
    for (int attempt = 0; attempt < 5; attempt++) {
      assertEquals(1000L << attempt, recovery.nextDelayMillis(true));
      recovery.ready(true, 0);
      recovery.lost(60000);
    }
    assertEquals(-1, recovery.nextDelayMillis(true));
    recovery.ready(true, 60000);
    recovery.syncCompleted();
    recovery.lost(100000);
    assertEquals(1000, recovery.nextDelayMillis(true));
  }

  @Test
  public void transientGattFailuresExcludePairingAndProtocolErrors() {
    for (int status : new int[] {0x85, android.bluetooth.BluetoothGatt.GATT_FAILURE,
        android.bluetooth.BluetoothGatt.GATT_CONNECTION_TIMEOUT,
        android.bluetooth.BluetoothGatt.GATT_CONNECTION_CONGESTED})
      assertTrue(BraceletClient.transientGattFailure(status));
    for (int status : new int[] {android.bluetooth.BluetoothGatt.GATT_INSUFFICIENT_AUTHENTICATION,
        android.bluetooth.BluetoothGatt.GATT_INSUFFICIENT_ENCRYPTION,
        android.bluetooth.BluetoothGatt.GATT_READ_NOT_PERMITTED,
        android.bluetooth.BluetoothGatt.GATT_INVALID_ATTRIBUTE_LENGTH,
        android.bluetooth.BluetoothGatt.GATT_REQUEST_NOT_SUPPORTED})
      assertFalse(BraceletClient.transientGattFailure(status));
  }

  private byte[] revisionPacket() {
    return new byte[] {
        1, 2, 0, 0, 1, 2, 3, 4, 5, 6, 7, (byte) 0x80, 12, 13, 14, (byte) 0xff, 0, 0, 0, 0
    };
  }

  @Test
  public void revisionChecksVersionReceiverIdentityAndReservedBytes() {
    byte[] valid = revisionPacket();
    BraceletProtocol.EventRevision revision = BraceletProtocol.eventRevision(valid);
    assertEquals(2, revision.receiver);
    assertEquals(0x8007060504030201L, revision.boot);
    assertEquals(0xff0e0d0cL, revision.newest);
    for (int index : new int[] {0, 1, 2, 3, 16, 17, 18, 19}) {
      byte[] malformed = valid.clone();
      malformed[index] = 9;
      assertThrows(IllegalArgumentException.class, () -> BraceletProtocol.eventRevision(malformed));
    }
    assertThrows(IllegalArgumentException.class,
        () -> BraceletProtocol.eventRevision(Arrays.copyOf(valid, 19)));
    Arrays.fill(valid, 4, 12, (byte) 0);
    assertThrows(IllegalArgumentException.class, () -> BraceletProtocol.eventRevision(valid));
  }

  @Test
  public void revisionsDuringWritesCoalesceAndCompletedSnapshotCoversDuplicateHints() {
    BraceletContinuity.EventUpdates updates = new BraceletContinuity.EventUpdates();
    BraceletProtocol.EventRevision revision = BraceletProtocol.eventRevision(revisionPacket());
    updates.changed(revision);
    updates.changed(revision);
    assertFalse(updates.beginIfIdle(false));
    assertTrue(updates.beginIfIdle(true));
    updates.changed(revision);
    updates.completed(new BraceletProtocol.SyncSnapshot(2, 4, revision.boot, 1, 0, revision.newest));
    assertFalse(updates.beginIfIdle(true));
    byte[] oldRevision = revisionPacket();
    oldRevision[12]--;
    updates.changed(BraceletProtocol.eventRevision(oldRevision));
    assertFalse(updates.beginIfIdle(true));
    byte[] receiverChange = revisionPacket();
    receiverChange[1] = 3;
    updates.changed(BraceletProtocol.eventRevision(receiverChange));
    assertTrue(updates.beginIfIdle(true));
    updates.request();
    updates.request();
    assertFalse(updates.beginIfIdle(false));
    assertTrue(updates.beginIfIdle(true));
    assertFalse(updates.beginIfIdle(true));
  }

  @Test
  public void backgroundCancelsQueuedPollAndRetainsNewEvents() {
    BraceletContinuity.EventUpdates updates = new BraceletContinuity.EventUpdates();
    updates.requestForegroundSync();
    assertFalse(updates.beginIfIdle(false));
    updates.backgrounded();
    assertFalse(updates.beginIfIdle(true));
    updates.changed(BraceletProtocol.eventRevision(revisionPacket()));
    updates.requestForegroundSync();
    updates.backgrounded();
    assertTrue(updates.beginIfIdle(true));
  }
}
