package edu.duke.smartify;

import static org.junit.Assert.*;

import org.junit.Test;

public class ScreenHierarchyTest {
  @Test
  public void backReturnsToTheScreenThatOpenedSettingsAndAlerts() {
    ScreenHierarchy screens = new ScreenHierarchy();
    screens.open("History");
    screens.open("Settings");
    screens.open("Bracelet alerts");
    ScreenHierarchy restored = new ScreenHierarchy(screens.path());
    assertEquals("Bracelet alerts", restored.current());
    assertTrue(restored.back());
    assertEquals("Settings", restored.current());
    assertTrue(restored.back());
    assertEquals("History", restored.current());
    assertTrue(restored.back());
    assertEquals("Home", restored.current());
    assertFalse(restored.back());
  }

  @Test
  public void tabSelectionStartsAtItsRootAndSharedLinksKeepTheirParent() {
    ScreenHierarchy screens = new ScreenHierarchy();
    screens.open("Bracelet alerts");
    screens.back();
    assertEquals("Home", screens.current());
    screens.open("Bracelet");
    screens.open("Device details");
    screens.back();
    assertEquals("Bracelet", screens.current());
    screens.open("Find signal");
    screens.open("Alarms");
    screens.back();
    assertEquals("Home", screens.current());
  }

  @Test
  public void deepLinkBuildsMissingParents() {
    ScreenHierarchy screens = new ScreenHierarchy();
    screens.enter("Voice control");
    screens.back();
    assertEquals("Settings", screens.current());
    screens.enter("Device details");
    screens.back();
    assertEquals("Bracelet", screens.current());
  }
}
