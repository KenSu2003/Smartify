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
                if (!"Home".equals(route)) go("Home");
                else finish();
              }
            });
    app = (SmartifyApplication) getApplication();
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
    route = name;
    render();
    scroll.smoothScrollTo(0, 0);
  }

  private TextView action(String label, Runnable run) {
    TextView b = text(label, 16, ACCENT);
    b.setGravity(Gravity.CENTER_VERTICAL);
    b.setMinHeight(dp(48));
    b.setPadding(dp(4), dp(6), dp(4), dp(6));
    b.setTypeface(null, Typeface.BOLD);
    b.setContentDescription(label);
    b.setFocusable(true);
    android.util.TypedValue t = new android.util.TypedValue();
    getTheme().resolveAttribute(android.R.attr.selectableItemBackground, t, true);
    b.setBackgroundResource(t.resourceId);
    b.setOnClickListener(v -> run.run());
    return b;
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
    LinearLayout labels = column();
    labels.addView(text(title, 17, TEXT));
    if (subtitle != null) labels.addView(text(subtitle, 13, MUTED));
    r.addView(labels, new LinearLayout.LayoutParams(0, -2, 1));
    r.addView(text("›", 26, MUTED));
    r.setOnClickListener(v -> run.run());
    r.setFocusable(true);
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
    c.addView(s, new LinearLayout.LayoutParams(-1, -2));
  }

  private void render() {
    if (root == null) return;
    int offset = scroll == null ? 0 : scroll.getScrollY();
    if (frame != null) root.removeView(frame);
    frame = column();
    root.addView(frame, 0, new FrameLayout.LayoutParams(-1, -1));
    LinearLayout header = new LinearLayout(this);
    header.setGravity(Gravity.CENTER_VERTICAL);
    header.setPadding(dp(24), dp(20), dp(20), dp(12));
    TextView title = text(route, 32, TEXT);
    title.setTypeface(null, Typeface.BOLD);
    header.addView(title, new LinearLayout.LayoutParams(0, -2, 1));
    header.addView(action("Settings", () -> go("Settings")));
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
      item.setTextSize(13);
      item.setGravity(Gravity.CENTER);
      item.setTextColor(name.equals(route) ? TEXT : MUTED);
      nav.addView(item, new LinearLayout.LayoutParams(0, dp(56), 1));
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
    if (app.demo()) {
      TextView mode = text("DEMO MODE", 12, ACCENT);
      mode.setLetterSpacing(.12f);
      content.addView(mode);
      space(content, 16);
    }
    LinearLayout c = card();
    info(
        c,
        s.ready ? "Your bracelet is connected" : "Your bracelet",
        s.ready
            ? (s.prototype ? "Prototype connected" : BraceletProtocol.receiverLabel(s.receiver))
            : "Connect to keep your alerts close.");
    space(c, 12);
    c.addView(text(synced(), 14, MUTED));
    c.addView(action(s.ready ? "View bracelet  ›" : "Connect bracelet  ›", () -> go("Bracelet")));
    section("RECENT EVENT");
    c = card();
    if (s.events.isEmpty())
      info(
          c,
          "You're up to date",
          s.lastSync == 0
              ? "Your events will appear after syncing."
              : "No events from your last sync.");
    else {
      EventRepository.Event event = s.events.get(0);
      info(c, event.kindLabel(), date(event.occurredAt));
      c.addView(text(event.outcomeLabel(), 14, MUTED));
    }
    c.addView(action("View history  ›", () -> go("History")));
    section("YOUR PREFERENCES");
    c = card();
    row(c, "Bracelet alerts", "Choose what reaches your wrist", () -> go("Bracelet alerts"));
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
          text("Some older events are no longer available on the bracelet.", 14, MUTED));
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
      c.addView(action("Refresh information", () -> app.client.refresh()));
      c.addView(
          action(
              "Disconnect",
              () -> {
                app.client.disconnect();
                stopService(new Intent(this, BraceletService.class));
              }));
    } else if (!s.busy) c.addView(action("Scan for bracelet", this::scan));
    if (!s.nearby.isEmpty() && !s.ready) {
      section("NEARBY");
      c = card();
      for (BraceletClient.NearbyDevice d : s.nearby)
        row(c, d.name, d.address, () -> connect(d.address));
    }
    section("EXPLORE");
    c = card();
    row(
        c,
        "Inside your bracelet",
        "3D model · prototype photo · wiring",
        () -> startActivity(new Intent(this, ExplorerActivity.class)));
    row(c, "Device details", "Connection and sync information", () -> go("Device details"));
    row(c, "Find signal", "Simulated direction and distance", () -> go("Find signal"));
  }

  private void details() {
    BraceletClient.Snapshot s = app.client.snapshot();
    LinearLayout c = card();
    info(
        c,
        "Device information",
        s.deviceID == 0
            ? "Connect a bracelet to read its information."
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
              "This prototype supports vibration testing. Install the shared firmware for event"
                  + " sync and notification controls.",
              15,
              MUTED));
  }

  private void settings() {
    LinearLayout c = card();
    toggle(
        c,
        "Demo mode",
        app.demo(),
        value -> {
          stopService(new Intent(this, BraceletService.class));
          app.setDemo(value);
        });
    c.addView(text("Try connection, events and alerts with a simulated bracelet.", 14, MUTED));
    c = card();
    row(c, "Bracelet alerts", "Calls, apps and home alerts", () -> go("Bracelet alerts"));
    row(
        c,
        "Phone notifications",
        getSystemService(NotificationManager.class).areNotificationsEnabled() ? "Allowed" : "Off",
        () -> requestNotifications());
    c = card();
    info(c, "Smartify", "Ken · Raul · Tianji");
    c.addView(text("Android · 0.1.0", 14, MUTED));
  }

  private void alerts() {
    BraceletClient.Snapshot s = app.client.snapshot();
    LinearLayout c = card();
    info(c, "Your wrist, your choice", app.settingsStatus());
    if (s.ready && s.settingsSupported && !s.busy)
      c.addView(action("Sync choices", app::retrySettings));
    if (!app.demo() && !s.settingsSupported)
      c.addView(text("Notification controls need the shared bracelet firmware.", 14, MUTED));
    section("HOME ALERTS");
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
    section("PHONE ALERTS");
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
    toggle(c, "Calls", app.calls(), app::setCalls);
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
                    : "Connect and enable phone alerts to relay new notifications.",
            14,
            MUTED));
    section("APPS");
    c = card();
    Set<String> apps = app.discovered();
    if (app.demo()) {
      apps.add("com.google.android.apps.messaging");
      apps.add("com.whatsapp");
    }
    if (apps.isEmpty())
      c.addView(text("Apps appear here when they send a notification.", 15, MUTED));
    List<String> sorted = new ArrayList<>(apps);
    Collections.sort(sorted);
    for (String p : sorted) toggle(c, appName(p), app.appAllowed(p), value -> app.setApp(p, value));
    if (app.demo()) {
      section("TRY AN ALERT");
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
      toast("This alert is turned off.");
      return;
    }
    if (!app.client.snapshot().ready) {
      toast("Connect the simulated bracelet first.");
      return;
    }
    ((DemoBraceletClient) app.client).simulateNotification(kind);
  }

  private void alarms() {
    LinearLayout c = card();
    row(c, "Add alarm", "Time, label and repeat", () -> editAlarm(null));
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
            "Alarms alert this phone. A connected bracelet also vibrates when Smartify alarms are"
                + " enabled in Bracelet alerts.",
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
    c.addView(text("Move the slider to explore the direction display.", 15, MUTED));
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

  private void showWelcome() {
    if (welcome != null) root.removeView(welcome);
    welcome = new FrameLayout(this);
    welcome.setClickable(true);
    welcome.setFocusable(true);
    welcome.setBackground(
        new GradientDrawable(
            GradientDrawable.Orientation.TL_BR, new int[] {0xff30343c, BG, 0xff151c27}));
    LinearLayout center = column();
    center.setGravity(Gravity.CENTER);
    ImageView icon = new ImageView(this);
    icon.setImageResource(R.mipmap.ic_launcher);
    center.addView(icon, new LinearLayout.LayoutParams(dp(104), dp(104)));
    space(center, 24);
    TextView name = text("Smartify", 44, TEXT);
    name.setTypeface(null, Typeface.BOLD);
    center.addView(name);
    space(center, 12);
    center.addView(text("Stay connected. Feel informed.", 16, MUTED));
    space(center, 60);
    center.addView(text("Developed by", 12, MUTED));
    space(center, 6);
    center.addView(text("Ken · Raul · Tianji", 15, ACCENT));
    welcome.addView(center, new FrameLayout.LayoutParams(-1, -1));
    root.addView(welcome, new FrameLayout.LayoutParams(-1, -1));
    FrameLayout shown = welcome;
    boolean motion =
        Settings.Global.getFloat(getContentResolver(), Settings.Global.ANIMATOR_DURATION_SCALE, 1)
            > 0;
    if (motion) {
      center.setAlpha(0);
      center.setTranslationY(dp(12));
      center.animate().alpha(1).translationY(0).setDuration(500).start();
    }
    handler.postDelayed(
        () -> {
          if (welcome != shown) return;
          if (motion)
            shown
                .animate()
                .alpha(0)
                .setDuration(260)
                .withEndAction(
                    () -> {
                      root.removeView(shown);
                      if (welcome == shown) welcome = null;
                    })
                .start();
          else {
            root.removeView(shown);
            welcome = null;
          }
        },
        1500);
  }
}
