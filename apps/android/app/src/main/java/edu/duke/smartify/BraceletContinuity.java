package edu.duke.smartify;

final class BraceletContinuity {
  private BraceletContinuity() {}

  static final class Recovery {
    private String address;
    private int attempt;
    private long readyAt;
    private boolean sessionSynced;

    Recovery(String address) {
      this.address = address;
    }

    String address() {
      return address;
    }

    void select(String address) {
      this.address = address;
      resetAttempts();
    }

    void resetAttempts() {
      attempt = 0;
    }

    void ready(boolean needsSync, long now) {
      readyAt = now;
      sessionSynced = !needsSync;
    }

    void syncCompleted() {
      sessionSynced = true;
    }

    void lost(long now) {
      // Short links that repeatedly stall on their first sync share one retry budget.
      if (sessionSynced && now - readyAt >= 30000) resetAttempts();
      sessionSynced = false;
    }

    long nextDelayMillis(boolean allowed) {
      if (!allowed || address == null || attempt >= 5) return -1;
      long delay = 1000L << attempt;
      attempt++;
      return delay;
    }
  }

  static final class EventUpdates {
    private boolean requested, foregroundSync;
    private BraceletProtocol.EventRevision revision;
    private BraceletProtocol.SyncSnapshot snapshot;

    void request() {
      requested = true;
    }

    void requestForegroundSync() {
      foregroundSync = true;
    }

    void backgrounded() {
      foregroundSync = false;
    }

    void changed(BraceletProtocol.EventRevision revision) {
      if (this.revision != null && this.revision.boot == revision.boot
          && this.revision.newest > revision.newest) return;
      this.revision = revision;
    }

    void completed(BraceletProtocol.SyncSnapshot snapshot) {
      this.snapshot = snapshot;
    }

    boolean beginIfIdle(boolean idle) {
      if (!idle) return false;
      boolean needsSync =
          requested || foregroundSync || (revision != null && !revision.coveredBy(snapshot));
      requested = false;
      foregroundSync = false;
      revision = null;
      return needsSync;
    }
  }
}
