package edu.duke.smartify;

import static org.junit.Assert.*;

import org.junit.Test;

public class BraceletProtocolTest {
  private static byte[] hex(String s) {
    String[] words = s.split(" ");
    byte[] b = new byte[words.length];
    for (int i = 0; i < b.length; i++) b[i] = (byte) Integer.parseInt(words[i], 16);
    return b;
  }

  @Test
  public void decodesUnsignedDeviceIdentityAndRejectsReservedBits() {
    byte[] b = hex("01 03 ff ff ff ff 01 02 03 04 05 06 07 08 02 00 02 02 00 00");
    BraceletProtocol.DeviceInfo info = BraceletProtocol.deviceInfo(b);
    assertEquals(4294967295L, info.sourceID);
    assertTrue(info.canPreview());
    b[18] = 1;
    assertThrows(IllegalArgumentException.class, () -> BraceletProtocol.deviceInfo(b));
  }

  @Test
  public void acceptsAllKnownPatternVersionsAndRejectsUnknownVersions() {
    byte[] b = hex("01 03 78 56 34 12 01 02 03 04 05 06 07 08 02 00 03 02 00 00");
    for (int version : new int[] {1, 2, 3}) {
      b[16] = (byte) version;
      BraceletProtocol.DeviceInfo info = BraceletProtocol.deviceInfo(b);
      assertEquals(version, info.patternVersion);
      assertEquals(0x12345678L, info.sourceID);
      assertEquals(0x0807060504030201L, info.bootSession);
      assertTrue(info.canPreview());
    }
    for (int version : new int[] {0, 4, 255}) {
      b[16] = (byte) version;
      assertThrows(IllegalArgumentException.class, () -> BraceletProtocol.deviceInfo(b));
    }
  }

  @Test
  public void versionAwarePreviewEncodesAllThreeValuesOnVersionsTwoAndThree() {
    for (int version : new int[] {2, 3}) {
      BraceletProtocol.DeviceInfo info = new BraceletProtocol.DeviceInfo(1, 1, 2, version, 2);
      for (int pattern : new int[] {1, 2, 3}) {
        byte[] expected = hex("01 04 2a 00 00 00 00 00 00 00 02 00 00 00 00 00 00 00 00 00");
        expected[10] = (byte) pattern;
        assertArrayEquals(expected, BraceletProtocol.preview(42, false, info, pattern));
      }
    }
  }

  @Test
  public void legacyPreviewRejectsValuesOtherThanTheOriginalValue() {
    BraceletProtocol.DeviceInfo info = new BraceletProtocol.DeviceInfo(1, 1, 2, 1, 2);
    assertArrayEquals(
        hex("01 04 2a 00 00 00 00 00 00 00 02 00 00 00 00 00 00 00 00 00"),
        BraceletProtocol.preview(42, false, info, 2));
    for (int pattern : new int[] {1, 3}) {
      assertThrows(
          IllegalArgumentException.class, () -> BraceletProtocol.preview(42, false, info, pattern));
    }
  }

  @Test
  public void versionAwarePreviewRejectsUnknownVersionsAndValues() {
    for (int version : new int[] {0, 4, 255}) {
      BraceletProtocol.DeviceInfo info = new BraceletProtocol.DeviceInfo(1, 1, 2, version, 2);
      assertThrows(
          IllegalArgumentException.class, () -> BraceletProtocol.preview(42, false, info, 2));
    }
    BraceletProtocol.DeviceInfo info = new BraceletProtocol.DeviceInfo(1, 1, 2, 3, 2);
    for (int pattern : new int[] {0, 4, 255}) {
      assertThrows(
          IllegalArgumentException.class, () -> BraceletProtocol.preview(42, false, info, pattern));
    }
  }

  @Test
  public void versionThreeWakePreviewUsesTheAlarmCommand() {
    BraceletProtocol.DeviceInfo info = new BraceletProtocol.DeviceInfo(1, 1, 2, 3, 2);
    byte[] expected = hex("01 07 2a 00 00 00 00 00 00 00 02 00 00 00 00 00 00 00 00 00");
    assertArrayEquals(expected, BraceletProtocol.preview(42, true, info, 2));
    assertArrayEquals(expected, BraceletProtocol.preview(42, true));
  }

  @Test
  public void encodesPreviewAndRelayWithoutContent() {
    assertArrayEquals(
        hex("01 04 2a 00 00 00 00 00 00 00 02 00 00 00 00 00 00 00 00 00"),
        BraceletProtocol.preview(42, false));
    assertArrayEquals(
        hex("01 03 2a 00 00 00 01 78 56 34 12 00 00 00 00 00 00 00 00 00"),
        BraceletProtocol.relay(3, 42, 1, 0x12345678L));
    assertThrows(IllegalArgumentException.class, () -> BraceletProtocol.relay(3, 42, 2, 0));
  }

  @Test
  public void validatesSnapshotBootAndRange() {
    byte[] b = hex("01 02 07 00 00 00 01 00 00 00 00 00 00 00 02 00 09 00 00 00");
    assertEquals(8, BraceletProtocol.snapshot(b, 7, 1).oldest());
    assertThrows(IllegalArgumentException.class, () -> BraceletProtocol.snapshot(b, 7, 2));
    b[14] = 10;
    assertThrows(IllegalArgumentException.class, () -> BraceletProtocol.snapshot(b, 7, 1));
  }

  @Test
  public void acceptsOnlyKnownPrototypeStates() {
    assertEquals(2, BraceletProtocol.prototypeState(new byte[] {'2'}));
    assertEquals(3, BraceletProtocol.prototypeState(new byte[] {3, 0}));
    assertThrows(
        IllegalArgumentException.class, () -> BraceletProtocol.prototypeState(new byte[] {4}));
    assertThrows(
        IllegalArgumentException.class, () -> BraceletProtocol.prototypeState(new byte[20]));
  }

  @Test
  public void rejectsMalformedSettingsAndRelayStatuses() {
    byte[] b = hex("01 00 00 00 00 00 00 01 00 00 00 00 00 00 00 00 00 00 0f 00");
    assertEquals(15, BraceletProtocol.settingsStatus(b).sourceMask);
    b[18] = 16;
    assertThrows(IllegalArgumentException.class, () -> BraceletProtocol.settingsStatus(b));
    byte[] relay = hex("01 01 09 00 00 00 05 00 00 00 00 00 00 00 00 00 00 00 00 00");
    assertEquals(5, BraceletProtocol.relayStatus(relay).status);
    final byte[] bad = relay.clone();
    bad[19] = 1;
    assertThrows(IllegalArgumentException.class, () -> BraceletProtocol.relayStatus(bad));
  }

  @Test
  public void writeAcknowledgementAloneCannotConfirmApplicationResult() {
    BraceletProtocol.Confirmation c = new BraceletProtocol.Confirmation(8, 42, 7);
    c.acknowledge();
    assertFalse(c.complete());
    assertFalse(c.receive(8, 41, 0));
    assertFalse(c.complete());
    assertFalse(c.receive(4, 42, 0));
    assertFalse(c.complete());
    assertTrue(c.receive(8, 42, 7));
    assertFalse(c.complete());
    assertTrue(c.receive(8, 42, 0));
    assertTrue(c.complete());
  }

  @Test
  public void earlyResultStillWaitsForWriteAndCannotRegressToPending() {
    BraceletProtocol.Confirmation c = new BraceletProtocol.Confirmation(1, 9, 5);
    assertTrue(c.receive(1, 9, 0));
    assertFalse(c.complete());
    assertFalse(c.receive(1, 9, 5));
    c.acknowledge();
    assertTrue(c.complete());
    assertEquals(0, c.status);
  }
}
