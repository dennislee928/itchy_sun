# Spike D1: Garmin sleep through the platform health stores

**Status:** implemented against HealthKit / Health Connect through the `health` plugin (v14). **Field coverage needs a device check.**

## What we rely on
- Garmin Connect writes sleep to **Apple Health**, with stages since a 2023 app update. Sources: the Garmin forums and Notebookcheck.
- Garmin integrated **Health Connect** around June 2025. Android Central reports that some metrics are withheld, so stage availability on Android is unverified.
- The **Garmin Health API** is for approved business partners only, so it isn't used.

## How the app copes with gaps
1. Priority: manual > Garmin > other wearable > phone "in bed" > steps-gap estimate (`mergeNight`).
2. Lower-priority sources fill only holes of 20 min or more, within 90 min of the primary span. Phone in-bed time never backfills (in bed ≠ asleep).
3. Steps-gap inference needs activity on **both** sides of the gap. A night with no step data produces no estimate, rather than a false 15-hour sleep.
4. `garminMissing` is shown when Garmin wrote data in the last 14 nights but not for this one.

## Device checklist (needs device)
- [ ] iPhone + Garmin: grant read access to Sleep and Steps, then check that `sourceName`/`sourceId` contain "Garmin" (`classifySource`).
- [ ] Android 14+ + Garmin Connect with Health Connect on: check which `SLEEP_*` types arrive (session only, or stages too).
- [ ] Apple Watch / Oura on the same phone: confirm `classifySource` → `wearable`.
- [ ] Home Assistant companion app: confirm phone/watch `sensor.*_battery_level` entities appear in `/api/states`.

## Device status
- This phone's battery comes from `native_bridge.DeviceHostApi.battery()`, which replaced `battery_plus` because of a dbus version conflict with `wakelock_plus`.
- Wearables and home devices come from Home Assistant (`device_class: battery`, plus `battery_charging` siblings). The long-lived token is kept in Keychain/Keystore.

## Proposed score
D: C1 4 · C2 4 · C3 3 · C4 4 = **15**. C3 is lowered because stage coverage depends on Garmin's Health Connect export. This is provisional, since the criteria names are missing from the reference.
