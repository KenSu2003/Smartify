package edu.duke.smartify;

import static org.junit.Assert.*;

import android.content.Context;
import android.content.ContextWrapper;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;
import org.junit.Test;
import org.junit.runner.RunWith;

@RunWith(AndroidJUnit4.class)
public class BraceletRecoveryTest {
  @Test
  public void foregroundRecoveryRequiresPermissionAndDisconnectCancelsAcrossLaunches() {
    Context target = InstrumentationRegistry.getInstrumentation().getTargetContext();
    boolean[] permission = {false};
    Context isolated = new ContextWrapper(target) {
      @Override public Context getApplicationContext() {
        return this;
      }

      @Override public SharedPreferences getSharedPreferences(String name, int mode) {
        return super.getSharedPreferences("recovery_test_" + name, mode);
      }

      @Override public int checkSelfPermission(String name) {
        return permission[0] ? PackageManager.PERMISSION_GRANTED : PackageManager.PERMISSION_DENIED;
      }
    };
    SharedPreferences prefs = isolated.getSharedPreferences("bracelet_connection", Context.MODE_PRIVATE);
    prefs.edit().putString("address", "10:20:30:40:50:60").commit();

    // All transitions run before the first delayed connection attempt can start.
    InstrumentationRegistry.getInstrumentation().runOnMainSync(() -> {
      BraceletClient client = new BraceletClient(isolated, null);
      try {
        client.setForeground(true);
        assertFalse(client.snapshot().reconnecting);
        client.setForeground(false);
        permission[0] = true;
        client.setForeground(true);
        assertTrue(client.snapshot().reconnecting);
        client.close();
        assertTrue(prefs.contains("address"));

        client = new BraceletClient(isolated, null);
        client.setForeground(true);
        assertTrue(client.snapshot().reconnecting);
        client.snapshot().ready = true;
        client.snapshot().busy = true;
        client.transportFailed("No response. Reconnect.");
        assertFalse(client.snapshot().ready);
        assertFalse(client.snapshot().busy);
        assertTrue(client.snapshot().reconnecting);
        client.disconnect();
        assertFalse(client.snapshot().reconnecting);
        assertFalse(prefs.contains("address"));
        client.close();

        client = new BraceletClient(isolated, null);
        client.setForeground(true);
        assertFalse(client.snapshot().reconnecting);
      } finally {
        client.close();
        prefs.edit().clear().commit();
      }
    });
  }
}
