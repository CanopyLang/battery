// CanopyBatteryModule.mm — the iOS module behind canopy/battery (module "Battery").
//
// iOS analog of android/.../modules/BatteryModule.java. "changes" is a live SUBSCRIPTION, so
// this subclasses CanopyStreamingModuleBase (the iOS StreamingJniModule: per-channel sinks,
// first-subscriber laziness, prime-on-subscribe), like canopy/navigation's
// CanopyLifecycleModule. "status" is a one-shot handler on the same module.
//
// Wire contract (must match Battery.can, Battery/Change.can and BatteryModule.java):
//   status  {}          -> {"level":<float 0.0..1.0>,"charging":<bool>,"plugged":<bool>}
//   changes {} (stream) -> the same object, primed on subscribe, then on every whole-percent
//                          level change, charging flip or plugged flip
//
// charging = UIDeviceBatteryStateCharging or Full. plugged = on external power: UIKit has only
// Unknown / Unplugged / Charging / Full, and a device on power is Charging or Full (iOS's
// optimized charging still reports Charging), so plugged equals charging there. Unknown (the
// Simulator) is unplugged.
//
// Android reads the sticky ACTION_BATTERY_CHANGED broadcast. The iOS analog is UIDevice's
// batteryLevel / batteryState, which need batteryMonitoringEnabled=YES first; they are
// MAIN-THREAD UIKit reads, so every read hops to the main queue (CanopyComplete and
// -emitOnChannel:event: hop to JS internally).
//
// changes: the first subscriber adds observers for UIDeviceBatteryStateDidChangeNotification
// and UIDeviceBatteryLevelDidChangeNotification; each emits only when the whole percent or
// charging or plugged differs from the last emit. Every subscribe also emits the current reading (the
// prime; Battery.can drops it for listeners that already have it). The observers are
// process-lived (never removed on unsubscribe), like Lifecycle's, so the base's cached last
// event stays current for later subscribers.
//
// batteryLevel is already 0.0..1.0 (matching Android's level/scale), or -1.0 when monitoring is
// unavailable (the Simulator), reported as level 0.0 + charging false rather than a rejection,
// so a UI never special-cases the Simulator.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#import "CanopyStreamingModuleBase.h"
#import "CanopyModuleSupport.h"

@interface CanopyBatteryModule : CanopyStreamingModuleBase
@end

@implementation CanopyBatteryModule {
  BOOL _observing;
  NSInteger _lastPercent;   // -1 until the first emit
  BOOL _lastCharging;
  BOOL _lastPlugged;
}

- (instancetype)initWithModuleName:(NSString *)name {
  if ((self = [super initWithModuleName:name])) { _lastPercent = -1; }
  return self;
}

// Main thread only. Enables monitoring (idempotent; left on, it is cheap).
static void readBattery(double *level, BOOL *charging, BOOL *plugged) {
  UIDevice *device = UIDevice.currentDevice;
  if (!device.isBatteryMonitoringEnabled) { device.batteryMonitoringEnabled = YES; }
  float raw = device.batteryLevel;  // 0.0..1.0, or -1.0 when unavailable
  double l = (raw < 0.0f) ? 0.0 : (double)raw;
  *level = (l > 1.0) ? 1.0 : l;
  UIDeviceBatteryState state = device.batteryState;
  *charging = (state == UIDeviceBatteryStateCharging || state == UIDeviceBatteryStateFull);
  // iOS has no "plugged but not charging" state: on power it reports Charging or Full.
  *plugged = *charging;
}

static NSString *statusJson(double level, BOOL charging, BOOL plugged) {
  return [NSString stringWithFormat:@"{\"level\":%.6f,\"charging\":%@,\"plugged\":%@}", level,
                                    charging ? @"true" : @"false", plugged ? @"true" : @"false"];
}

- (void)registerHandlers {
  [self onMethod:@"status"
         handler:^(NSString *args, NSString *callId, CanopyComplete complete) {
           dispatch_async(dispatch_get_main_queue(), ^{
             @try {
               double level; BOOL charging, plugged;
               readBattery(&level, &charging, &plugged);
               CanopyResolve(complete,
                             @{ @"level": @(level), @"charging": @(charging), @"plugged": @(plugged) });
             } @catch (NSException *e) {
               CanopyReject(complete, @"rejected", e.reason ?: @"Battery.status: unexpected error");
             }
           });
         }];

  // Stream: the base has recorded the sink and primed the cached reading; emit the current one
  // too (a reading taken now, in case the cache predates a change).
  __weak CanopyBatteryModule *weakSelf = self;
  [self onMethod:@"changes"
         handler:^(NSString *args, NSString *callId, CanopyComplete complete) {
           dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf emitReading:YES]; });
         }];
}

- (void)onFirstSubscriber:(NSString *)channel args:(NSString *)argsJson {
  if (![channel isEqualToString:@"changes"] || _observing) { return; }
  _observing = YES;
  NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
  [nc addObserver:self
         selector:@selector(onBatteryChanged)
             name:UIDeviceBatteryStateDidChangeNotification
           object:nil];
  [nc addObserver:self
         selector:@selector(onBatteryChanged)
             name:UIDeviceBatteryLevelDidChangeNotification
           object:nil];
  UIDevice.currentDevice.batteryMonitoringEnabled = YES;  // main queue (see the base header)
}

- (void)onBatteryChanged {
  if (NSThread.isMainThread) { [self emitReading:NO]; }
  else { dispatch_async(dispatch_get_main_queue(), ^{ [self emitReading:NO]; }); }
}

// Main thread only (all state is touched there).
- (void)emitReading:(BOOL)always {
  double level; BOOL charging, plugged;
  readBattery(&level, &charging, &plugged);
  NSInteger percent = (NSInteger)llround(level * 100.0);
  if (!always && percent == _lastPercent && charging == _lastCharging && plugged == _lastPlugged) {
    return;
  }
  _lastPercent = percent;
  _lastCharging = charging;
  _lastPlugged = plugged;
  [self emitOnChannel:@"changes" event:statusJson(level, charging, plugged)];
}

- (void)dealloc {
  [NSNotificationCenter.defaultCenter removeObserver:self];
}

@end
