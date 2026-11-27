package edu.duke.smartify;

import java.util.HashMap;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;

/** Local notification selection. Titles and bodies never enter this policy. */
public final class NotificationPolicy {
  private final String ownPackage;
  private final Set<String> blocked = new HashSet<>();

  private static final class Seen {
    long uid, postedAt;
    boolean removed;

    Seen(long postedAt) {
      this.postedAt = postedAt;
    }
  }

  private final Map<String, Seen> seen = new HashMap<>();
  private boolean master, calls = true, active;
  private long startedAt, nextID = 1;
  private long evictedThrough = Long.MIN_VALUE;
  private static final int MAX_KEYS = 2048;

  public NotificationPolicy(String ownPackage) {
    this.ownPackage = ownPackage;
  }

  public synchronized void setMasterEnabled(boolean enabled) {
    master = enabled;
  }

  public synchronized void setCallsAllowed(boolean allowed) {
    calls = allowed;
  }

  public synchronized void setAppAllowed(String packageName, boolean allowed) {
    if (packageName == null) return;
    if (allowed) blocked.remove(packageName);
    else blocked.add(packageName);
  }

  public synchronized boolean isAppAllowed(String packageName) {
    return !blocked.contains(packageName);
  }

  public synchronized void beginSession(long timestamp) {
    seen.clear();
    nextID = 1;
    evictedThrough = Long.MIN_VALUE;
    startedAt = timestamp;
    active = true;
  }

  public synchronized void endSession() {
    active = false;
    seen.clear();
  }

  public synchronized long accept(
      String packageName, String key, int kind, long postedAt, boolean groupSummary) {
    if (!active || key == null || packageName == null || (kind != 1 && kind != 2)) return 0;
    Seen previous = seen.get(key);
    if (previous != null && (!previous.removed || postedAt <= previous.postedAt)) {
      if (!previous.removed) previous.postedAt = Math.max(previous.postedAt, postedAt);
      return 0;
    }
    if (nextID > 0xffffffffL) return 0;
    if (previous == null) {
      if (postedAt <= evictedThrough) return 0;
      if (seen.size() >= MAX_KEYS && !recycleRemoved(postedAt)) return 0;
    }
    Seen entry = new Seen(postedAt);
    seen.put(key, entry);
    if (!master
        || postedAt < startedAt
        || groupSummary
        || ownPackage.equals(packageName)
        || (kind == 1 ? !calls : blocked.contains(packageName))) return 0;
    long id = nextID++;
    entry.uid = id;
    return id;
  }

  private boolean recycleRemoved(long incomingPostedAt) {
    String oldestKey = null;
    long oldestPostedAt = Long.MAX_VALUE;
    for (Map.Entry<String, Seen> item : seen.entrySet()) {
      Seen entry = item.getValue();
      if (entry.removed && (oldestKey == null || entry.postedAt < oldestPostedAt)) {
        oldestKey = item.getKey();
        oldestPostedAt = entry.postedAt;
      }
    }
    if (oldestKey == null) return false;
    long nextFloor = Math.max(evictedThrough, oldestPostedAt);
    // Keep active keys. Once a removed key is recycled, its old post must stay rejected.
    if (incomingPostedAt <= nextFloor) return false;
    seen.remove(oldestKey);
    evictedThrough = nextFloor;
    return true;
  }

  public synchronized long removed(String key) {
    Seen entry = seen.get(key);
    if (entry == null || entry.removed) return 0;
    long uid = entry.uid;
    entry.uid = 0;
    entry.removed = true;
    return uid;
  }

  public synchronized long suppress(String key) {
    Seen entry = seen.get(key);
    if (entry == null) return 0;
    long uid = entry.uid;
    entry.uid = 0;
    return uid;
  }
}
