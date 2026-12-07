package edu.duke.smartify;

import android.content.*;

public final class AlarmReceiver extends BroadcastReceiver {
  @Override
  public void onReceive(Context context, Intent intent) {
    if ("edu.duke.smartify.ALARM".equals(intent.getAction()))
      AlarmScheduler.fire(context, intent.getIntExtra("id", -1), intent.getLongExtra("scheduledAt", 0));
    else AlarmScheduler.restore(context, false);
  }
}
