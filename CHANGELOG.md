# Changelog

## 1.1.0 (unreleased)

- **The Canopy API now lives in this package** (CONSOLIDATION W2-4, rules R1 and R2). The module
  is `Battery` (was `Native.Battery` in canopy/native 0.1.0, which no longer exposes it as of 0.2.0).
  Same functions, types and wire contract.
- `BatteryModule.java` completes every call through the host runtime's `com.canopyhost.ModuleReply`
  (CONSOLIDATION W2-3); its private resolve/reject copies are gone. No wire change.
- Added `tests/Test/Battery.can` (device-free contract tests on `Native.Testing.Host`) and the
  `canopy/test` test dependency. Depends on canopy/native 0.2.0 or later.
- Migration: depend on `canopy/battery` and replace `import Native.Battery` with `import Battery`
  (`Native.Battery.status` becomes `Battery.status`).
