// BatteryModule.java — the Android module behind canopy/battery (module "Battery").
//
// "changes" is a live SUBSCRIPTION, so native.json declares it as a streaming channel and the
// C++ side is a canopy::StreamingJniModule: __canopy_call("Battery", method, …) routes to
// invoke() here, and events go out through StreamingBridge.emit(...). "status" stays a one-shot
// call resolved through ModuleReply. canopy-native autolinks it from this package's native.json.
//
// Wire contract (must match src/Battery.can and src/Battery/Change.can):
//   status  {}          -> {"level":<float 0.0..1.0>,"charging":<bool>,"plugged":<bool>}
//   changes {} (stream) -> the same object, primed on subscribe, then on every whole-percent
//                          level change, charging flip or plugged flip
//
// status reads the sticky ACTION_BATTERY_CHANGED broadcast synchronously (registerReceiver(null,
// …) returns the last sticky Intent immediately), so no thread hop is needed.
//
// changes: the C++ StreamingJniModule calls invoke("changes", args, "") (sentinel callId="") on
// EVERY subscribe. The first one registers a receiver on the application context for
// ACTION_BATTERY_CHANGED (sent often: voltage and temperature updates too),
// ACTION_POWER_CONNECTED and ACTION_POWER_DISCONNECTED. Each broadcast re-reads the battery
// state and emits only when the whole percent, charging or plugged differs from the last emit, so the
// bridge is not flooded. Every subscribe also emits the current reading (the prime), so a new
// stream is right at once; src/Battery.can drops it for listeners that already have it. The
// receiver is process-lived, like LifecycleModule's observers: cheap, and it keeps the C++
// side's cached last event (replayed to later subscribers) current.
//
// "charging" means BATTERY_STATUS_CHARGING or _FULL. "plugged" means EXTRA_PLUGGED != 0 (AC,
// USB, wireless, dock): a plugged device that holds its charge at a limit reports
// BATTERY_STATUS_NOT_CHARGING, so only "plugged" says it is docked. The power broadcasts can
// arrive just before the sticky battery state follows; the next ACTION_BATTERY_CHANGED (sent on
// every plug change) then emits the settled state.
//
// THREADING: the receiver runs on the main thread; StreamingBridge.emit hops onto the JS thread
// internally. The last-emitted state is guarded by the class lock.
package com.canopyhost.modules;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.BatteryManager;
import android.os.Build;

import com.canopyhost.ModuleReply;
import com.canopyhost.MainActivity;

import org.json.JSONObject;

public final class BatteryModule {

  public static final String MODULE = "Battery";

  private static boolean observing = false;
  private static int lastPercent = -1;
  private static boolean lastCharging = false;
  private static boolean lastPlugged = false;

  public static void invoke(String method, String argsJson, String callId) {
    try {
      switch (method) {
        case "status": {
          Context ctx = MainActivity.appContext();
          if (ctx == null) { ModuleReply.err(callId, "rejected", "no application context"); break; }

          Intent i = ctx.registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
          if (i == null) { ModuleReply.err(callId, "rejected", "no battery status available"); break; }

          ModuleReply.ok(callId, json(level(i), charging(i), plugged(i)));
          break;
        }
        case "changes":
          subscribe();  // stream notify (callId ""): never resolved
          break;
        default:
          ModuleReply.err(callId, "module_not_found", "Battery." + method);
      }
    } catch (Throwable t) {
      ModuleReply.err(callId, t);
    }
  }

  // ---- changes --------------------------------------------------------------

  private static synchronized void subscribe() {
    Context ctx = MainActivity.appContext();
    if (ctx == null) { return; }
    if (!observing) {
      IntentFilter filter = new IntentFilter();
      filter.addAction(Intent.ACTION_BATTERY_CHANGED);
      filter.addAction(Intent.ACTION_POWER_CONNECTED);
      filter.addAction(Intent.ACTION_POWER_DISCONNECTED);
      BroadcastReceiver receiver = new BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent intent) { onBroadcast(c, intent); }
      };
      // System broadcasts reach a not-exported receiver; Android 14 wants the flag stated.
      Intent sticky = Build.VERSION.SDK_INT >= 33
          ? ctx.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
          : ctx.registerReceiver(receiver, filter);
      observing = true;
      if (sticky != null) { emitAlways(sticky); return; }
    }
    Intent now = ctx.registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
    if (now != null) { emitAlways(now); }
  }

  private static void onBroadcast(Context ctx, Intent intent) {
    // The power broadcasts carry no battery extras: read the sticky battery state instead.
    Intent battery = Intent.ACTION_BATTERY_CHANGED.equals(intent.getAction())
        ? intent
        : ctx.registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
    if (battery != null) { emitIfChanged(battery); }
  }

  private static synchronized void emitIfChanged(Intent battery) {
    double level = level(battery);
    boolean charging = charging(battery);
    boolean plugged = plugged(battery);
    int percent = (int) Math.round(level * 100.0);
    if (percent == lastPercent && charging == lastCharging && plugged == lastPlugged) { return; }
    emit(level, percent, charging, plugged);
  }

  private static synchronized void emitAlways(Intent battery) {
    double level = level(battery);
    emit(level, (int) Math.round(level * 100.0), charging(battery), plugged(battery));
  }

  private static void emit(double level, int percent, boolean charging, boolean plugged) {
    lastPercent = percent;
    lastCharging = charging;
    lastPlugged = plugged;
    try {
      StreamingBridge.emit(MODULE, "changes", json(level, charging, plugged));
    } catch (Throwable ignored) {
      // a JSON failure cannot happen for two primitives; never crash the receiver
    }
  }

  // ---- reading the sticky Intent --------------------------------------------

  private static double level(Intent i) {
    int level = i.getIntExtra(BatteryManager.EXTRA_LEVEL, -1);
    int scale = i.getIntExtra(BatteryManager.EXTRA_SCALE, -1);
    return (level >= 0 && scale > 0) ? Math.min(1.0, (double) level / (double) scale) : 0.0;
  }

  private static boolean charging(Intent i) {
    int status = i.getIntExtra(BatteryManager.EXTRA_STATUS, -1);
    return status == BatteryManager.BATTERY_STATUS_CHARGING
        || status == BatteryManager.BATTERY_STATUS_FULL;
  }

  private static boolean plugged(Intent i) {
    return i.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0;
  }

  private static String json(double level, boolean charging, boolean plugged)
      throws org.json.JSONException {
    JSONObject out = new JSONObject();
    out.put("level", level);
    out.put("charging", charging);
    out.put("plugged", plugged);
    return out.toString();
  }

  private BatteryModule() {}
}
