# RP6 Power Control

**English** | [繁體中文](README.zh-TW.md)

A **Decky Loader** plugin for [Retroid Pocket 6 (omarchy-rp6)](../../README.md) that provides four-tier SM8550 performance profiles, independent fan overrides, per-game auto-switching, and live hardware telemetry directly inside the Steam Quick Access Menu (QAM).

## Screenshots

| Decky QAM Entry | RP6 Power Control Panel (zh-TW UI) |
|---|---|
| <img src="../../docs/images/rp6-decky-power-qam.png" width="440" alt="RP6 Power Control listed inside the Steam Big Picture Decky QAM tab"> | <img src="../../docs/images/rp6-decky-power-panel.png" width="440" alt="RP6 Power Control plugin panel showing four-tier slider, fan override dropdown, and live hardware telemetry"> |

## Four-Tier SM8550 Profiles

| Tier | Profile ID | CPU Max (`policy0` / `policy3` / `policy7`) | GPU (`3d00000.gpu`) | Default Fan | Best For |
|---|---|---|---|---|---|
| **Eco** (省電) | `eco` | `1459 / 1785 / 1843 MHz` | `220–475 MHz` (`simple_ondemand`) | `quiet` | 2D games, emulators, maximum battery life |
| **Balanced** (平衡) | `balanced` | `1555 / 2054 / 2092 MHz` | `220–615 MHz` (`simple_ondemand`) | `balanced` | Daily indie / light 3D, cool & quiet |
| **Performance** (效能) | `performance` | `1785 / 2323 / 2476 MHz` | `220–680 MHz` (`simple_ondemand`) | `balanced` | Heavy 3D / Proton without X3 thermal spikes |
| **Max** (極限) | `max` | `2016 / 2803 / 3187 MHz` | `220–680 MHz` (`performance`) | `performance` | Full uncapped clock speed |

## Features

- **4-tier performance slider**: Adjusts CPU `cpufreq` policies (`policy0`, `policy3`, `policy7`), GPU `devfreq` (`3d00000.gpu`), and linked `rp6-fan-mode` profile in one step.
- **Independent fan override**: Keep fan `follow`ing the active tier or pin it to `quiet`, `balanced`, `performance`, or kernel `auto`.
- **Global & per-game profiles**: Toggle **使用此遊戲獨立設定** while a game is running; the background watcher monitors `Router.MainRunningApp` and switches automatically on game launch/exit (restoring global on exit).
- **Live telemetry (2 s refresh)**: Displays real-time CPU clocks/caps and `cpuss0`/`cpu7` temps, GPU clock/governor/temp, fan RPM/PWM/mode, and battery percentage/status/wattage (`current_now * voltage_now`)/temperature.
- **Thumbstick RGB control**: Optional **搖桿燈環 (RGB)** section reusing `/usr/local/bin/rp6-rgb` (`leds_htr3212`, capped at `180/255` hardware brightness) with toggle, 7 color presets, brightness slider, boot restore, and automatic s2idle sleep-off / wake-restore via `rp6-rgb-sleep`.
- **Single source of truth**: Reuses `/usr/local/bin/rp6-power-mode` and `/usr/local/bin/rp6-rgb` for sysfs control and persists settings in `/var/lib/rp6/power-mode.json` and `/var/lib/rp6/rgb.json`, restored on boot by `rp6-power-restore.service` and on Gamescope session entry/exit.

## Installation & CLI Usage

Deploy from the repository root:

```bash
./scripts/27-phase5-decky-power-control.sh --host rp6
# Skip local npm build if dist/index.js is already built:
./scripts/27-phase5-decky-power-control.sh --host rp6 --skip-build
```

Use the same backend directly from SSH or desktop terminals:

```bash
rp6-power-mode status
rp6-power-mode status --json
rp6-power-mode set performance
rp6-power-mode set max --fan quiet
rp6-power-mode fan follow
rp6-power-mode restore

rp6-rgb status
rp6-rgb set cyan --brightness 40
rp6-rgb off
```
