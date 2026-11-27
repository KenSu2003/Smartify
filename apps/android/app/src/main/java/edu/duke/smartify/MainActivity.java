package edu.duke.smartify;

import android.Manifest;
import android.app.*;
import android.content.*;
import android.content.pm.PackageManager;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.*;
import android.provider.Settings;
import android.view.*;
import android.widget.*;
import java.text.DateFormat;
import java.util.*;

public final class MainActivity extends androidx.activity.ComponentActivity {
  private static final int BG = 0xff0b0d10,
      CARD = 0xff1a1d22,
      TEXT = 0xfff1f3f7,
      MUTED = 0xffa9afba,
      ACCENT = 0xffdce5f3;
  private SmartifyApplication app;
  private FrameLayout root;
  private LinearLayout frame, content;
  private ScrollView scroll;
  private String route = "Home";
  private FrameLayout welcome;
  private final Handler handler = new Handler(Looper.getMainLooper());
  private final Runnable observer = () -> handler.post(this::render);
  private final Runnable clock =
      new Runnable() {
        public void run() {
          if ("Home".equals(route)) render();
          handler.postDelayed(this, 30000);
        }
      };
  private boolean scanAfterPermission;
  private AlarmScheduler.Entry alarmDraft;
  private TimePicker draftPicker;
  private EditText draftLabel;
  private Switch draftDaily;
  private AlertDialog alarmDialog;

  @Override
  public void onCreate(Bundle state) {
    super.onCreate(state);
    getOnBackPressedDispatcher()
        .addCallback(
            this,
            new androidx.activity.OnBackPressedCallback(true) {
              @Override
              public void handleOnBackPressed() {
                if (welcome != null) {
                  dismissWelcome(welcome, Settings.Global.getFloat(getContentResolver(), Settings.Global.ANIMATOR_DURATION_SCALE, 1) > 0);
                  return;
                }
                if (!"Home".equals(route)) go("Home");
                else finish();
              }
            });
    app = (SmartifyApplication) getApplication();
    if (developerTools() && getIntent().getBooleanExtra("simulate_bracelet", false)) app.setDemo(true);
    if (state != null) route = state.getString("route", "Home");
    else if (getIntent().hasExtra("route")) route = getIntent().getStringExtra("route");
    root = new FrameLayout(this);
    root.setBackgroundColor(BG);
    root.setOnApplyWindowInsetsListener(
        (v, i) -> {
          if (Build.VERSION.SDK_INT >= 30) {
            android.graphics.Insets in =
                i.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
            v.setPadding(in.left, in.top, in.right, in.bottom);
          } else
            v.setPadding(
                i.getSystemWindowInsetLeft(),
                i.getSystemWindowInsetTop(),
                i.getSystemWindowInsetRight(),
                i.getSystemWindowInsetBottom());
          return i;
        });
    setContentView(root);
    render();
    if (state != null && state.containsKey("alarmID")) {
      AlarmScheduler.Entry e =
          new AlarmScheduler.Entry(
              state.getInt("alarmID"),
              state.getInt("alarmHour"),
              state.getInt("alarmMinute"),
              state.getString("alarmLabel"),
              state.getBoolean("alarmEnabled"),
              state.getBoolean("alarmDaily"));
      editAlarm(e);
    }
  }

  @Override
  protected void onStart() {
    super.onStart();
    app.observe(observer);
    render();
    showWelcome();
    handler.postDelayed(clock, 30000);
  }

  @Override
  protected void onResume() {
    super.onResume();
    AlarmScheduler.restore(this);
    app.changed();
    render();
  }

  @Override
  protected void onStop() {
    app.removeObserver(observer);
    handler.removeCallbacks(clock);
    if (welcome != null) {
      root.removeView(welcome);
      welcome = null;
    }
    super.onStop();
  }

  @Override
  protected void onSaveInstanceState(Bundle out) {
    out.putString("route", route);
    if (alarmDialog != null && alarmDialog.isShowing() && alarmDraft != null) {
      out.putInt("alarmID", alarmDraft.id);
      out.putInt("alarmHour", draftPicker.getHour());
      out.putInt("alarmMinute", draftPicker.getMinute());
      out.putString("alarmLabel", draftLabel.getText().toString());
      out.putBoolean("alarmEnabled", alarmDraft.enabled);
      out.putBoolean("alarmDaily", draftDaily.isChecked());
    }
    super.onSaveInstanceState(out);
  }

  private int dp(float n) {
    return Math.round(n * getResources().getDisplayMetrics().density);
  }

  private GradientDrawable shape(int color, int radius) {
    GradientDrawable d = new GradientDrawable();
    d.setColor(color);
    d.setCornerRadius(dp(radius));
    return d;
  }

  private TextView text(String s, int size, int color) {
    TextView v = new TextView(this);
    v.setText(s);
    v.setTextSize(size);
    v.setTextColor(color);
    v.setLineSpacing(dp(3), 1);
    return v;
  }

  private LinearLayout column() {
    LinearLayout l = new LinearLayout(this);
    l.setOrientation(LinearLayout.VERTICAL);
    return l;
  }

  private void space(LinearLayout parent, int height) {
    View v = new View(this);
    parent.addView(v, new LinearLayout.LayoutParams(1, dp(height)));
  }

  private void go(String name) {
    if (name.equals(route)) return;
    content.animate().cancel();
    route = name;
    render();
    scroll.scrollTo(0, 0);
    content.setAlpha(0.65f);
    content.setTranslationY(dp(6));
    content.animate().alpha(1).translationY(0).setDuration(240)
        .setInterpolator(new android.view.animation.DecelerateInterpolator()).start();
  }

  private TextView action(String label, Runnable run) {
    TextView b = text(label, 16, ACCENT);
    b.setGravity(Gravity.CENTER_VERTICAL);
    b.setMinHeight(dp(48));
    b.setPadding(dp(4), dp(6), dp(4), dp(6));
    b.setTypeface(null, Typeface.BOLD);
    b.setContentDescription(label.replace("  ›", ""));
    b.setAccessibilityDelegate(new View.AccessibilityDelegate() {
      @Override public void onInitializeAccessibilityNodeInfo(View host, android.view.accessibility.AccessibilityNodeInfo node) {
        super.onInitializeAccessibilityNodeInfo(host, node);
        node.setClassName("android.widget.Button");
      }
    });
    if (label.equals("Scan for bracelet") || label.equals("Test vibration")
        || label.equals("Sync now") || label.equals("Disconnect")) {
      b.setCompoundDrawables(symbol(iconResource(label), 20), null, null, null);
      b.setCompoundDrawablePadding(dp(12));
    }
    b.setFocusable(true);
    android.util.TypedValue t = new android.util.TypedValue();
    getTheme().resolveAttribute(android.R.attr.selectableItemBackground, t, true);
    b.setBackgroundResource(t.resourceId);
    b.setOnClickListener(v -> run.run());
    return b;
  }

  private int iconResource(String label) {
    switch (label.replace("  ›", "")) {
      case "Home": return R.drawable.ic_house;
      case "History": case "View history": return R.drawable.ic_clock3;
      case "Alarms": case "Smartify alarms": case "Add alarm": return R.drawable.ic_alarm_clock;
      case "Bracelet": case "View bracelet": case "Connect bracelet": case "Bracelet alerts": return R.drawable.ic_watch;
      case "Doorbell": return R.drawable.ic_door_open;
      case "Sound detected": return R.drawable.ic_audio_lines;
      case "Fire alarm": return R.drawable.ic_flame;
      case "Incoming calls": return R.drawable.ic_phone;
      case "Messages": case "WhatsApp": return R.drawable.ic_message_circle;
      case "Mail": return R.drawable.ic_mail;
      case "Phone alerts": case "Phone notifications": case "Notification access": return R.drawable.ic_bell_ring;
      case "Demo mode": return R.drawable.ic_flask_conical;
      case "Device details": return R.drawable.ic_info;
      case "Find signal": case "Scan for bracelet": return R.drawable.ic_radar;
      case "Settings": return R.drawable.ic_settings2;
      case "Voice control": case "Voice Access setup": case "Open accessibility settings": return R.drawable.ic_mic;
      case "Sync now": return R.drawable.ic_refresh_cw;
      case "Test vibration": return R.drawable.ic_vibrate;
      case "Disconnect": return R.drawable.ic_bluetooth_off;
      default: return R.drawable.ic_app_window;
    }
  }

  private android.graphics.drawable.Drawable symbol(int resource, int size) {
    android.graphics.drawable.Drawable d = getDrawable(resource).mutate();
    d.setBounds(0, 0, dp(size), dp(size));
    return d;
  }

  private ImageView badge(int resource) {
    ImageView image = new ImageView(this);
    image.setImageResource(resource);
    image.setPadding(dp(6), dp(6), dp(6), dp(6));
    image.setBackground(shape(0xff30353d, 7));
    image.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
    return image;
  }

  private boolean developerTools() {
    return (getApplicationInfo().flags & android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0
        && getIntent().getBooleanExtra("developer_tools", false);
  }

  private LinearLayout card() {
    LinearLayout c = column();
    c.setPadding(dp(20), dp(14), dp(20), dp(14));
    c.setBackground(shape(CARD, 24));
    LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, -2);
    p.bottomMargin = dp(14);
    content.addView(c, p);
    return c;
  }

  private void section(String label) {
    TextView t = text(label, 14, MUTED);
    t.setPadding(dp(4), dp(12), 0, dp(12));
    content.addView(t);
  }

  private void info(LinearLayout c, String title, String subtitle) {
    TextView h = text(title, 20, TEXT);
    h.setTypeface(null, Typeface.BOLD);
    c.addView(h);
    if (subtitle != null && !subtitle.isEmpty()) {
      space(c, 7);
      c.addView(text(subtitle, 15, MUTED));
    }
  }

  private void row(LinearLayout c, String title, String subtitle, Runnable run) {
    LinearLayout r = new LinearLayout(this);
    r.setGravity(Gravity.CENTER_VERTICAL);
    r.setPadding(0, dp(10), 0, dp(10));
    r.setMinimumHeight(dp(64));
    LinearLayout.LayoutParams iconParams = new LinearLayout.LayoutParams(dp(30), dp(30));
    iconParams.rightMargin = dp(12);
    r.addView(badge(iconResource(title)), iconParams);
    LinearLayout labels = column();
    labels.addView(text(title, 17, TEXT));
    if (subtitle != null) labels.addView(text(subtitle, 13, MUTED));
    r.addView(labels, new LinearLayout.LayoutParams(0, -2, 1));
    ImageView chevron = new ImageView(this);
    chevron.setImageResource(R.drawable.ic_chevron_right);
    chevron.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
    r.addView(chevron, new LinearLayout.LayoutParams(dp(18), dp(18)));
    r.setOnClickListener(v -> run.run());
    r.setFocusable(true);
    r.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_YES);
    labels.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
    r.setAccessibilityDelegate(new View.AccessibilityDelegate() {
      @Override public void onInitializeAccessibilityNodeInfo(View host, android.view.accessibility.AccessibilityNodeInfo node) {
        super.onInitializeAccessibilityNodeInfo(host, node);
        node.setClassName("android.widget.Button");
      }
    });
    r.setContentDescription(title + (subtitle == null ? "" : ", " + subtitle));
    c.addView(r);
  }

  private void toggle(
      LinearLayout c, String label, boolean checked, java.util.function.Consumer<Boolean> change) {
    Switch s = new Switch(this);
    s.setText(label);
    s.setTextColor(TEXT);
    s.setTextSize(16);
    s.setMinHeight(dp(56));
    s.setPadding(0, dp(4), 0, dp(4));
    s.setChecked(checked);
    s.setOnCheckedChangeListener((b, value) -> change.accept(value));
    LinearLayout row = new LinearLayout(this);
    row.setGravity(Gravity.CENTER_VERTICAL);
    LinearLayout.LayoutParams iconParams = new LinearLayout.LayoutParams(dp(30), dp(30));
    iconParams.rightMargin = dp(12);
    row.addView(badge(iconResource(label)), iconParams);
    row.addView(s, new LinearLayout.LayoutParams(0, -2, 1));
    c.addView(row, new LinearLayout.LayoutParams(-1, -2));
  }

  private void render() {
    if (root == null) return;
    int offset = scroll == null ? 0 : scroll.getScrollY();
    if (frame != null) root.removeView(frame);
    frame = column();
    if (welcome != null) frame.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
    root.addView(frame, 0, new FrameLayout.LayoutParams(-1, -1));
    LinearLayout header = new LinearLayout(this);
    header.setGravity(Gravity.CENTER_VERTICAL);
    header.setPadding(dp(24), dp(20), dp(20), dp(12));
    TextView title = text(route, 32, TEXT);
    title.setTypeface(null, Typeface.BOLD);
    if (Build.VERSION.SDK_INT >= 28) title.setAccessibilityHeading(true);
    header.addView(title, new LinearLayout.LayoutParams(0, -2, 1));
    TextView settings = action("Settings", () -> go("Settings"));
    settings.setText("");
    settings.setGravity(Gravity.CENTER);
    settings.setCompoundDrawables(symbol(R.drawable.ic_settings2, 24), null, null, null);
    settings.setPadding(dp(12), 0, dp(12), 0);
    header.addView(settings, new LinearLayout.LayoutParams(dp(48), dp(48)));
    frame.addView(header);
    scroll = new ScrollView(this);
    scroll.setFillViewport(true);
    scroll.setClipToPadding(false);
    content = column();
    content.setPadding(dp(20), dp(10), dp(20), dp(24));
    scroll.addView(content);
    frame.addView(scroll, new LinearLayout.LayoutParams(-1, 0, 1));
    switch (route) {
      case "Bracelet":
        bracelet();
        break;
      case "History":
        history();
        break;
      case "Alarms":
        alarms();
        break;
      case "Settings":
        settings();
        break;
      case "Bracelet alerts":
        alerts();
        break;
      case "Device details":
        details();
        break;
      case "Voice control":
        voiceControl();
        break;
      case "Find signal":
        signal();
        break;
      default:
        home();
    }
    LinearLayout nav = new LinearLayout(this);
    nav.setPadding(dp(12), dp(4), dp(12), dp(4));
    nav.setBackgroundColor(BG);
    for (String name : new String[] {"Home", "History", "Alarms", "Bracelet"}) {
      TextView item = action(name, () -> go(name));
      item.setTextSize(12);
      item.setCompoundDrawables(null, symbol(iconResource(name), 22), null, null);
      item.setCompoundDrawablePadding(dp(4));
      item.setGravity(Gravity.CENTER);
      item.setTextColor(name.equals(route) ? TEXT : MUTED);
      nav.addView(item, new LinearLayout.LayoutParams(0, dp(64), 1));
    }
    frame.addView(nav);
    scroll.post(() -> scroll.scrollTo(0, offset));
  }

  private String synced() {
    long at = app.client.snapshot().lastSync;
    if (at == 0) return "Connect to sync your events";
    if (!app.client.snapshot().ready) return "Saved on this phone";
    long seconds = Math.max(0, (System.currentTimeMillis() - at) / 1000);
    return seconds < 60 ? "Synced just now" : "Synced " + (seconds / 60) + " min ago";
  }

  private void home() {
    BraceletClient.Snapshot s = app.client.snapshot();
    LinearLayout c = card();
    info(
        c,
        s.ready ? "Connected" : "Your bracelet",
        s.ready
            ? (s.prototype ? "Prototype connected" : BraceletProtocol.receiverLabel(s.receiver))
            : "Not connected");
    space(c, 12);
    c.addView(text(synced(), 14, MUTED));
    c.addView(action(s.ready ? "View bracelet  ›" : "Connect bracelet  ›", () -> go("Bracelet")));
    section("Recent event");
    c = card();
    if (s.events.isEmpty())
      info(
          c,
          "No events yet",
          s.lastSync == 0
              ? "Connect to sync events."
              : null);
    else {
      EventRepository.Event event = s.events.get(0);
      info(c, event.kindLabel(), date(event.occurredAt));
      c.addView(text(event.outcomeLabel(), 14, MUTED));
    }
    c.addView(action("View history  ›", () -> go("History")));
    section("Preferences");
    c = card();
    row(c, "Bracelet alerts", null, () -> go("Bracelet alerts"));
    row(c, "Alarms", AlarmScheduler.entries(this).size() + " saved", () -> go("Alarms"));
  }

  private String date(long millis) {
    return DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT)
        .format(new Date(millis));
  }

  private void history() {
    BraceletClient.Snapshot s = app.client.snapshot();
    content.addView(text(synced(), 14, MUTED));
    space(content, 16);
    if (s.historyBreak)
      content.addView(
          text("Some earlier events are unavailable.", 14, MUTED));
    if (s.events.isEmpty()) info(card(), "No events yet", "Connect your bracelet to sync.");
    for (EventRepository.Event e : s.events) {
      LinearLayout c = card();
      info(c, e.kindLabel(), date(e.occurredAt));
      c.addView(text(e.outcomeLabel(), 14, MUTED));
    }
  }

  private void bracelet() {
    BraceletClient.Snapshot s = app.client.snapshot();
    LinearLayout c = card();
    info(
        c,
        s.connection,
        app.demo()
            ? "Simulated bracelet"
            : s.prototype ? "Prototype bracelet" : "Smartify bracelet");
    space(c, 10);
    c.addView(text(s.message, 15, MUTED));
    if (s.ready) {
      c.addView(action("Test vibration", () -> app.client.preview()));
      c.addView(action("Sync now", () -> app.client.refresh()));
      c.addView(
          action(
              "Disconnect",
              () -> {
                app.client.disconnect();
                stopService(new Intent(this, BraceletService.class));
              }));
    } else if (!s.busy) c.addView(action("Scan for bracelet", this::scan));
    if (!s.nearby.isEmpty() && !s.ready) {
      section("Nearby");
      c = card();
      for (BraceletClient.NearbyDevice d : s.nearby)
        row(c, d.name, d.address, () -> connect(d.address));
    }
    c = card();
    row(c, "Device details", null, () -> go("Device details"));
    if (developerTools()) row(c, "Find signal", "Simulation", () -> go("Find signal"));
  }

  private void details() {
    BraceletClient.Snapshot s = app.client.snapshot();
    LinearLayout c = card();
    info(
        c,
        "Device information",
        s.deviceID == 0
            ? "Connect your bracelet."
            : String.format(Locale.ROOT, "Device ID · %08X", s.deviceID));
    if (s.info != null) {
      space(c, 12);
      c.addView(text("Mode · " + s.info.modeLabel(), 16, TEXT));
      c.addView(text("Pattern version · " + s.info.patternVersion, 16, TEXT));
    }
    space(c, 12);
    c.addView(text(synced(), 15, MUTED));
    c.addView(text("Saved events · " + s.events.size(), 15, MUTED));
    if (s.prototype)
      c.addView(
          text(
              "Event sync and alert settings unavailable.",
              15,
              MUTED));
  }

  private void settings() {
    LinearLayout c = card();
    row(c, "Bracelet alerts", null, () -> go("Bracelet alerts"));
    row(c, "Voice control", "Voice Access", () -> go("Voice control"));
    row(c, "Show welcome", null, () -> showWelcome(false));
    row(
        c,
        "Phone notifications",
        getSystemService(NotificationManager.class).areNotificationsEnabled() ? "Allowed" : "Off",
        () -> requestNotifications());
    c = card();
    info(c, "Smartify", "Smartify team");
    if (developerTools()) {
      c = card();
      toggle(c, "Demo mode", app.demo(), value -> {
        stopService(new Intent(this, BraceletService.class));
        app.setDemo(value);
      });
      row(c, "Bracelet model", null,
          () -> startActivity(new Intent(this, ExplorerActivity.class)));
    }
    c.addView(text("Android · 0.1.0", 14, MUTED));
  }

  private void voiceControl() {
    LinearLayout c = card();
    row(c, "Open accessibility settings", "Voice Access",
        () -> startActivity(new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)));
    row(c, "Voice Access setup", null,
        () -> startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse("https://support.google.com/accessibility/android/answer/6151848"))));
    section("Try saying");
    c = card();
    for (String command : new String[] {"Tap Scan for bracelet", "Tap Fire alarm", "Scroll down", "Show numbers"})
      c.addView(text(command, 16, TEXT));
  }

  private void alerts() {
    BraceletClient.Snapshot s = app.client.snapshot();
    LinearLayout c = card();
    info(c, "Alert settings", app.settingsStatus());
    if (s.ready && s.settingsSupported && !s.busy)
      c.addView(action("Sync choices", app::retrySettings));
    if (!app.demo() && !s.settingsSupported)
      c.addView(text(s.ready ? "Firmware update required." : "Connect to load settings.", 14, MUTED));
    section("Home alerts");
    c = card();
    String[] names = {"Doorbell", "Sound detected", "Fire alarm", "Smartify alarms"};
    for (int i = 0; i < 4; i++) {
      final int bit = 1 << i;
      toggle(
          c,
          names[i],
          (app.sources() & bit) != 0,
          value -> app.setSources(value ? app.sources() | bit : app.sources() & ~bit));
    }
    section("Phone alerts");
    c = card();
    toggle(
        c,
        "Phone alerts",
        app.phoneAlerts(),
        value -> {
          app.setPhoneAlerts(value);
          if (value && !app.demo() && !app.notificationAccess())
            startActivity(new Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS));
        });
    toggle(c, "Incoming calls", app.calls(), app::setCalls);
    if (!app.demo())
      row(
          c,
          "Notification access",
          app.notificationAccess() ? "Allowed" : "Open Android settings",
          () -> startActivity(new Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)));
    c.addView(
        text(
            app.demo()
                ? "Simulated phone alerts"
                : s.relayEnabled
                    ? "Phone alerts connected"
                    : "Phone alerts not connected",
            14,
            MUTED));
    section("Apps");
    c = card();
    Set<String> apps = app.discovered();
    if (app.demo()) {
      apps.add("com.google.android.apps.messaging");
      apps.add("com.whatsapp");
    }
    if (apps.isEmpty())
      c.addView(text("Apps appear after their first notification.", 15, MUTED));
    List<String> sorted = new ArrayList<>(apps);
    Collections.sort(sorted);
    for (String p : sorted) toggle(c, appName(p), app.appAllowed(p), value -> app.setApp(p, value));
    if (app.demo()) {
      section("Try an alert");
      c = card();
      c.addView(action("Preview a call", () -> demoAlert(1, "Phone")));
      c.addView(
          action("Preview a message", () -> demoAlert(2, "com.google.android.apps.messaging")));
      c.addView(text(s.message, 14, MUTED));
    }
  }

  private String appName(String p) {
    if (p.equals("com.google.android.apps.messaging")) return "Messages";
    if (p.equals("com.whatsapp")) return "WhatsApp";
    try {
      return getPackageManager()
          .getApplicationLabel(getPackageManager().getApplicationInfo(p, 0))
          .toString();
    } catch (PackageManager.NameNotFoundException e) {
      return p;
    }
  }

  private void demoAlert(int kind, String p) {
    boolean allowed = app.phoneAlerts() && (kind == 1 ? app.calls() : app.appAllowed(p));
    if (!allowed) {
      toast("Alert off");
      return;
    }
    if (!app.client.snapshot().ready) {
      toast("Connect your bracelet");
      return;
    }
    ((DemoBraceletClient) app.client).simulateNotification(kind);
  }

  private void alarms() {
    LinearLayout c = card();
    row(c, "Add alarm", null, () -> editAlarm(null));
    if (!AlarmScheduler.exactAllowed(this))
      row(
          c,
          "Allow alarms",
          "Required for scheduled alerts",
          () ->
              startActivity(
                  new Intent(
                      Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                      Uri.parse("package:" + getPackageName()))));
    if (!getSystemService(NotificationManager.class).areNotificationsEnabled())
      row(c, "Allow notifications", "Show and sound your alarms", this::requestNotifications);
    for (AlarmScheduler.Entry e : AlarmScheduler.entries(this)) {
      c = card();
      toggle(
          c,
          e.time(),
          e.enabled,
          value -> {
            e.enabled = value;
            AlarmScheduler.save(this, e);
            render();
          });
      row(c, e.label, e.daily ? "Every day" : "Once", () -> editAlarm(e));
    }
    content.addView(
        text(
            "Bracelet vibration needs a connection and Smartify alarms on.",
            14,
            MUTED));
  }

  private void editAlarm(AlarmScheduler.Entry original) {
    Calendar now = Calendar.getInstance();
    AlarmScheduler.Entry e =
        original == null
            ? new AlarmScheduler.Entry(
                (int) (System.currentTimeMillis() % 1000000000),
                now.get(Calendar.HOUR_OF_DAY),
                now.get(Calendar.MINUTE),
                "Alarm",
                true,
                false)
            : new AlarmScheduler.Entry(
                original.id,
                original.hour,
                original.minute,
                original.label,
                original.enabled,
                original.daily);
    LinearLayout form = column();
    form.setPadding(dp(20), dp(12), dp(20), 0);
    TimePicker picker = new TimePicker(this);
    picker.setIs24HourView(true);
    picker.setHour(e.hour);
    picker.setMinute(e.minute);
    form.addView(picker);
    EditText label = new EditText(this);
    label.setSingleLine(true);
    label.setHint("Label");
    label.setContentDescription("Alarm label");
    label.setText(e.label);
    form.addView(label);
    Switch daily = new Switch(this);
    daily.setText("Repeat daily");
    daily.setMinHeight(dp(56));
    daily.setChecked(e.daily);
    form.addView(daily);
    AlertDialog.Builder b =
        new AlertDialog.Builder(this)
            .setTitle(original == null ? "Add alarm" : "Edit alarm")
            .setView(form)
            .setNegativeButton("Cancel", null)
            .setPositiveButton(
                "Save",
                (d, w) -> {
                  e.hour = picker.getHour();
                  e.minute = picker.getMinute();
                  e.daily = daily.isChecked();
                  e.label = label.getText().toString().trim();
                  if (e.label.isEmpty()) e.label = "Alarm";
                  AlarmScheduler.save(this, e);
                  requestNotifications();
                  render();
                });
    if (original != null)
      b.setNeutralButton(
          "Delete",
          (d, w) -> {
            AlarmScheduler.delete(this, e);
            render();
          });
    alarmDraft = e;
    draftPicker = picker;
    draftLabel = label;
    draftDaily = daily;
    alarmDialog = b.create();
    alarmDialog.setOnDismissListener(
        d -> {
          alarmDraft = null;
          alarmDialog = null;
        });
    alarmDialog.show();
  }

  private void signal() {
    LinearLayout c = card();
    info(c, "Find signal", "Simulation");
    TextView arrow = text("↗", 112, ACCENT);
    arrow.setGravity(Gravity.CENTER);
    c.addView(arrow);
    TextView distance = text("3.2 m", 30, TEXT);
    distance.setGravity(Gravity.CENTER);
    c.addView(distance);
    SeekBar slider = new SeekBar(this);
    slider.setMax(100);
    slider.setProgress(30);
    slider.setContentDescription("Simulated position");
    slider.setOnSeekBarChangeListener(
        new SeekBar.OnSeekBarChangeListener() {
          public void onProgressChanged(SeekBar s, int p, boolean user) {
            arrow.setRotation(p * 2 - 60);
            distance.setText(String.format(Locale.US, "%.1f m", 6.2 - p * .055));
          }

          public void onStartTrackingTouch(SeekBar s) {}

          public void onStopTrackingTouch(SeekBar s) {}
        });
    c.addView(slider);
  }

  private void scan() {
    if (app.demo()) {
      app.client.scan();
      return;
    }
    List<String> needs = new ArrayList<>();
    String[] permissions =
        Build.VERSION.SDK_INT >= 31
            ? new String[] {
              Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT
            }
            : new String[] {Manifest.permission.ACCESS_FINE_LOCATION};
    for (String p : permissions)
      if (checkSelfPermission(p) != PackageManager.PERMISSION_GRANTED) needs.add(p);
    if (!needs.isEmpty()) {
      scanAfterPermission = true;
      requestPermissions(needs.toArray(new String[0]), 1);
    } else app.client.scan();
  }

  private void connect(String address) {
    app.client.connect(address);
    if (!app.demo()
        && ("Connecting".equals(app.client.snapshot().connection) || app.client.snapshot().ready)) {
      requestNotifications();
      startForegroundService(new Intent(this, BraceletService.class));
    }
  }

  private void requestNotifications() {
    if (Build.VERSION.SDK_INT >= 33
        && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)
            != PackageManager.PERMISSION_GRANTED)
      requestPermissions(new String[] {Manifest.permission.POST_NOTIFICATIONS}, 2);
    else if (!getSystemService(NotificationManager.class).areNotificationsEnabled())
      startActivity(
          new Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
              .putExtra(Settings.EXTRA_APP_PACKAGE, getPackageName()));
  }

  @Override
  public void onRequestPermissionsResult(int code, String[] names, int[] grants) {
    super.onRequestPermissionsResult(code, names, grants);
    if (code == 1 && scanAfterPermission) {
      scanAfterPermission = false;
      app.client.scan();
    }
    render();
  }

  private void toast(String message) {
    Toast.makeText(this, message, Toast.LENGTH_SHORT).show();
  }

  private void showWelcome() { showWelcome(true); }

  private void showWelcome(boolean automatic) {
    if (welcome != null) root.removeView(welcome);
    welcome = new FrameLayout(this);
    welcome.setClickable(true);
    welcome.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
    if (Build.VERSION.SDK_INT >= 28) welcome.setAccessibilityPaneTitle("Welcome");
    if (frame != null) frame.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
    welcome.setBackground(
        new GradientDrawable(
            GradientDrawable.Orientation.TL_BR, new int[] {0xff30343c, BG, 0xff151c27}));
    LinearLayout center = column();
    center.setGravity(Gravity.CENTER);
    boolean motion =
        Settings.Global.getFloat(getContentResolver(), Settings.Global.ANIMATOR_DURATION_SCALE, 1) > 0;
    welcome.addView(new WelcomeGalaxyView(this, motion), new FrameLayout.LayoutParams(-1, -1));
    TextView name = text("Smartify", 40, TEXT);
    name.setTypeface(null, Typeface.BOLD);
    name.setGravity(Gravity.CENTER);
    if (Build.VERSION.SDK_INT >= 28) name.setAccessibilityHeading(true);
    center.addView(name);
    space(center, 60);
    TextView credit = text("Developed by", 12, MUTED);
    credit.setGravity(Gravity.CENTER);
    center.addView(credit);
    space(center, 6);
    for (String developer : new String[] {"Tianji Li", "Ken Su", "Raul Ng Tang"}) {
      TextView person = text(developer, 16, ACCENT);
      person.setGravity(Gravity.CENTER);
      center.addView(person);
    }
    welcome.addView(center, new FrameLayout.LayoutParams(-1, -1));
    FrameLayout shown = welcome;
    TextView enter = action("Continue", () -> dismissWelcome(shown, motion));
    enter.setContentDescription("Continue");
    enter.setBackgroundColor(android.graphics.Color.TRANSPARENT);
    enter.setCompoundDrawables(null, null, symbol(R.drawable.ic_arrow_right, 18), null);
    enter.setCompoundDrawablePadding(dp(12));
    enter.setGravity(Gravity.CENTER);
    enter.setTypeface(null, Typeface.NORMAL);
    FrameLayout.LayoutParams enterLayout = new FrameLayout.LayoutParams(dp(140), dp(48), Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
    enterLayout.bottomMargin = dp(24);
    welcome.addView(enter, enterLayout);
    root.addView(welcome, new FrameLayout.LayoutParams(-1, -1));
    name.post(() -> name.performAccessibilityAction(android.view.accessibility.AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS, null));
    if (motion) {
      center.setAlpha(0);
      center.setTranslationY(dp(12));
      center.animate().alpha(1).translationY(0).setDuration(500).start();
    }
    if (automatic && !getSystemService(android.view.accessibility.AccessibilityManager.class).isTouchExplorationEnabled())
      handler.postDelayed(() -> dismissWelcome(shown, motion), 2500);
  }

  private void dismissWelcome(FrameLayout shown, boolean motion) {
    if (welcome != shown) return;
    welcome = null;
    if (frame != null) {
      frame.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_AUTO);
      if (frame.getChildAt(0) instanceof android.view.ViewGroup) {
        View heading = ((android.view.ViewGroup) frame.getChildAt(0)).getChildAt(0);
        heading.performAccessibilityAction(android.view.accessibility.AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS, null);
      }
    }
    if (motion) shown.animate().alpha(0).setDuration(260)
        .withEndAction(() -> root.removeView(shown)).start();
    else root.removeView(shown);
  }
}
