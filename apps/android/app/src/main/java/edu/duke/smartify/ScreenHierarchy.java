package edu.duke.smartify;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

final class ScreenHierarchy {
  private final ArrayList<String> path = new ArrayList<>(Collections.singletonList("Home"));

  ScreenHierarchy() {}

  ScreenHierarchy(List<String> saved) {
    if (saved != null) for (String name : saved) open(name);
  }

  ArrayList<String> path() {
    return new ArrayList<>(path);
  }

  String current() {
    return path.get(path.size() - 1);
  }

  void enter(String name) {
    open("Home");
    if ("Device details".equals(name) || "Find signal".equals(name)) open("Bracelet");
    if ("Voice control".equals(name) || "Bracelet alerts".equals(name)) open("Settings");
    open(name);
  }

  void open(String name) {
    if (name == null) return;
    switch (name) {
      case "Home":
      case "History":
      case "Alarms":
      case "Bracelet":
        path.subList(1, path.size()).clear();
        if (!"Home".equals(name)) path.add(name);
        break;
      case "Settings":
      case "Voice control":
      case "Bracelet alerts":
      case "Device details":
      case "Find signal":
        int ancestor = path.indexOf(name);
        if (ancestor < 0) path.add(name);
        else path.subList(ancestor + 1, path.size()).clear();
        break;
      default:
        break;
    }
  }

  boolean back() {
    if (path.size() == 1) return false;
    path.remove(path.size() - 1);
    return true;
  }
}
