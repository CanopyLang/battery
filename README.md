# canopy/battery

Read the battery level (0.0..1.0) and whether it is charging. No permission is needed.

Under CONSOLIDATION rule R1 (`canopy/native/plans/CONSOLIDATION.md`) the package owns every part
of the capability:

| Part | File |
|---|---|
| Canopy API | `src/Battery.can` (module `Battery`) |
| Android impl | `native/android/BatteryModule.java` |
| iOS impl | `native/ios/CanopyBatteryModule.mm` ([MAC-VALIDATE]: not compiled on a Mac yet) |
| Autolink manifest | `native.json` (module `Battery`, kind `jni`) |

## Usage

Add `canopy/battery` to the app's dependencies and import the module:

```elm
import Battery
import Task

Task.attempt GotBattery Battery.status
```

`canopy-native` finds the package in the dependency graph, adds its `native/android` and
`native/ios` sources to the app build and generates the `registerModule("Battery")` call. No edits to
`canopy/native` or the host shell are needed. Without the native module linked (a web build) the
call fails with `Native.Module.ModuleNotFound "Battery"`.

## Wire contract

| Method | Args | Reply |
|---|---|---|
| `status` | `{}` | `{"level": Float, "charging": Bool}` (level 0.0..1.0; charging is true while charging or full) |

Errors use the shared `{"code", "message"}` shape (`com.canopyhost.ModuleReply`), which
`Native.Module` reports as `Rejected "code:message"`.

## Tests

```sh
canopy test tests/
```

`Native.Testing.Host` (canopy/native) stands in for the host dispatcher: the tests check the
module and method names, the args JSON, the reply decoding, a rejection and the
`ModuleNotFound` failure.
