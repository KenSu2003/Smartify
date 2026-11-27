package edu.duke.smartify;

import android.app.Notification;
import android.service.notification.NotificationListenerService;
import android.service.notification.StatusBarNotification;

public final class PhoneNotificationService extends NotificationListenerService {
  @Override
  public void onListenerConnected() {
    SmartifyApplication.instance.listenerReady(true);
  }

  @Override
  public void onListenerDisconnected() {
    SmartifyApplication app = SmartifyApplication.instance;
    if (app != null) {
      app.listenerReady(false);
    }
  }

  @Override
  public void onNotificationPosted(StatusBarNotification item) {
    Notification n = item.getNotification();
    int kind = Notification.CATEGORY_CALL.equals(n.category) ? 1 : 2;
    boolean summary = (n.flags & Notification.FLAG_GROUP_SUMMARY) != 0;
    // Ongoing service notices do not represent a new alert. Calls remain eligible.
    if (kind == 2 && (n.flags & Notification.FLAG_ONGOING_EVENT) != 0) return;
    SmartifyApplication.instance.notification(
        item.getPackageName(), item.getKey(), kind, item.getPostTime(), summary);
  }

  @Override
  public void onNotificationRemoved(StatusBarNotification item) {
    SmartifyApplication.instance.removed(item.getKey());
  }
}
