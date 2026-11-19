package edu.duke.smartify.sound;

/**
 * Scaffold only — not wired into an Android Gradle module yet.
 *
 * Intended shape (Sound Notifications equivalent):
 *   1. Foreground service holds RECORD_AUDIO + a persistent notification.
 *   2. AudioRecord captures 16 kHz mono PCM.
 *   3. MediaPipe AudioClassifier (YAMNet, AUDIO_STREAM) scores each window.
 *   4. labels_map.json maps category → bracelet code 1 / 2 / 3.
 *   5. On a hit (after cooldown), write one byte to the bracelet code characteristic.
 *
 * Bracelet BLE (bracelet/src/ble_patterns.cpp):
 *   Service  19b20000-e8f2-537e-4f6c-d104768a1214
 *   Code     19b20001-e8f2-537e-4f6c-d104768a1214
 *
 * Dependencies to add later:
 *   implementation("com.google.mediapipe:tasks-audio:<version>")
 *   assets/yamnet.tflite
 *
 * Bring the full app from feat/shared-platform-demo, then replace the
 * BraceletClient write stub below with a real GATT write.
 */
public final class SoundClassifierService {
  public static final String BRACELET_SERVICE_UUID =
      "19b20000-e8f2-537e-4f6c-d104768a1214";
  public static final String BRACELET_CODE_UUID =
      "19b20001-e8f2-537e-4f6c-d104768a1214";

  public static final int CODE_SLOW = 1;
  public static final int CODE_MEDIUM = 2;
  public static final int CODE_FAST = 3;

  private SoundClassifierService() {}

  /** Placeholder for the mapped vibration write. */
  public interface BraceletCodeWriter {
    void writeCode(int code);
  }

  /**
   * Map a YAMNet category name to a bracelet code, or -1 if unmapped / below
   * threshold. Real implementation should load labels_map.json from assets.
   */
  public static int mapLabel(String categoryName, float score) {
    if (categoryName == null) {
      return -1;
    }
    switch (categoryName) {
      case "Fire alarm":
      case "Smoke detector, smoke alarm":
      case "Siren":
      case "Civil defense siren":
        return score >= 0.25f ? CODE_FAST : -1;
      case "Doorbell":
        return score >= 0.30f ? CODE_MEDIUM : -1;
      case "Knock":
      case "Shatter":
      case "Glass":
      case "Baby cry, infant cry":
        return score >= 0.30f ? CODE_SLOW : -1;
      default:
        return -1;
    }
  }
}
