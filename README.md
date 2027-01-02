# omarchy-rp6

**English** | [繁體中文](README.zh-TW.md) | [简体中文](README.zh-CN.md)

A native **Omarchy 4.6.3 (Arch Linux ARM64 + Hyprland 0.57.2 + Quickshell)** port for the **Retroid Pocket 6 (RP6, Qualcomm QCS8550 / SM8550, Adreno 740)**.

The entire workflow uses a **non-destructive stock UEFI (`VOL−`) + microSD dual-boot** setup—no proot/chroot, and it **never writes to internal UFS, `abl_a`, or `abl_b` partitions**.

Full technical porting plan: [docs/omarchy-rp6-porting-plan.md](docs/omarchy-rp6-porting-plan.md)

Hardware verification & handoff notes: [docs/AGY-HANDOFF.md](docs/AGY-HANDOFF.md)

<p align="center">
  <img src="docs/images/rp6-omarchy.png" width="920" alt="Retroid Pocket 6 running the Omarchy desktop">
</p>

The chassis is the gray RP6 front view, with the D-pad on top and colored face buttons. The screen is a `grim` capture from this unit at 22:23 on 2026-12-24.

## Table of Contents

- [Hardware Verification Status](#hardware-verification-status-2026-12-26-phases-14a-passed-phase-4b-active)
- [Handheld Big-Icon Launcher & Gaming Mode](#handheld-big-icon-launcher--gaming-mode)
  - [Steam / Proton Gaming Notes](#steam--proton-gaming-notes)
  - [Decky Loader & RP6 Agent Doctor](#decky-loader--rp6-agent-doctor)
  - [RP6 Power Control (Four-Tier Performance Decky Plugin)](#rp6-power-control-four-tier-performance-decky-plugin)
- [On-Screen Keyboard (Squeekboard + Fcitx5)](#on-screen-keyboard-squeekboard--fcitx5)
- [Chinese Voice Input & Read-Aloud](#chinese-voice-input--read-aloud)
- [Architecture & Kernel Patches](#architecture--kernel-patches)
- [Repository Structure](#repository-structure)
- [Prerequisites (x86_64 Arch / Omarchy Host)](#prerequisites-x86_64-arch--omarchy-host)
- [Full Build & Deployment Workflow](#full-build--deployment-workflow)
  - [Phase 1: Build and Flash a Bootable microSD Image](#phase-1-build-and-flash-a-bootable-microsd-image)
  - [Phases 2–5: Deploy Full Omarchy 4.6.3 Desktop, Expand Rootfs & Gaming Mode](#phases-25-deploy-full-omarchy-463-desktop-expand-rootfs--gaming-mode)
- [Important Safety Notes & Acknowledgments](#important-safety-notes--acknowledgments)
- [License](#license)

## Hardware Verification Status (2026-12-26, Phases 1–4A Passed; Phase 4B Active)

| Subsystem | Status | Notes |
|---|---|---|
| Kernel & Boot | ✅ Working | `7.3.0-omarchy-rp6+`, stock UEFI (`VOL−`) + standalone GRUB AA64 + `OMARCHY_ESP` / `OMARCHY_ROOT` |
| Built-in Display | ✅ Working | Visionox VTDR6130 `1080×1920@120Hz` DSC AMOLED, `fbcon=rotate:3` / Wayland `transform=1` (upright landscape, `scale=1.5`), lights up directly on cold and warm boots |
| GPU Acceleration | ✅ Working | Freedreno FD740 OpenGL 4.6 / GLES 3.2, Turnip Adreno 740 Vulkan 1.4.363 (Mesa 26.3.2) |
| Touchscreen | ✅ Working | FocalTech FT5452 (`generic ft5x06 (8d)`), `input.touchdevice.transform = 1`, accurate four-quadrant touch alignment |
| Gamepad | ✅ Working | `RetroidPocket Gamepad` (`rsinput`, `0x2020:0x3001`, `event1` / `js0`), analog sticks and triggers read live |
| Audio | ✅ Working | AudioReach + `SM8550-RetroidPocket-I2S` + `snd-soc-aw88166` stereo speakers (440 Hz playback verified by ear) + PipeWire / WirePlumber / RTKit |
| Bluetooth 5.4 | ✅ Working | WCN7850 `hci0` assigned a persistent locally administered address (`02:52:50:XX:YY:ZZ`) via `rp6-bt-bdaddr.service`; `bt-agent` ready automatically |
| Wi-Fi 7 | ✅ Working | WCN7850 `wlp1s0` (`ath12k_wifi7`), 5 GHz AP connectivity and package downloads verified |
| USB-C Debug Networking | ✅ Working | `rp6-usb-gadget.service` (USB ECM `172.16.42.1/24`) with passwordless SSH |
| Power / Thermals / Backlight | ✅ Working | `upower` (`qcom-battmgr-bat`), `omarchy-power-profiles-daemon`, `pwmfan`, `brightnessctl` (panel and RGB stick LEDs) |
| Full Desktop | ✅ Working | `omarchy 4.6.3-1` + `greetd` (`graphical.target` autologin on `tty1`) + `Quickshell` (top bar, App Grid dock, `.webp` wallpaper), `0` failed system/user units, no polkit prompts |
| microSD Expansion | ✅ Working | `19-phase4-expand-rootfs.sh` verified online expansion of `OMARCHY_ROOT` (ext4) to the full 1 TB microSD capacity (`953.1 GiB` / `895 GiB` available) |
| Handheld UX / Suspend | ✅ Phase 4B | `s2idle`, desktop sticks/face buttons/right-stick toggle, themed Squeekboard + Fcitx5 OSK (EN / Zhuyin / Array 30, split & centered), Chinese voice I/O (`voxtype-bin 1.4.0` + `SenseVoiceSmall-Q8_0.gguf` + `opencc s2twp`, dual-track `rp6-tts`, PipeWire `rnnoise`), `rp6.launcher` big-icon touch/gamepad hub (`SUPER+SHIFT+L`, bar + dock), `rp6-gaming-mode` (`steam`/`retroarch`/`ppsspp`), `rp6-ui-scale` (`1.5×`/`2.0×`), `rp6-screen-off`, `rp6-backlight.service`, `rp6-mirror` (`wayvnc`), `rp6-fand` / `rp6-fan-mode` fan curves, `zram-generator` (`5.6G` `lzo-rle`), and `journald` cap (`64M` / `14day`) are verified. Desktop mode maps `M1` to `Super+Ctrl+T`, `M2` to `Super+W` (close window), `X` to `Backspace`, and `Start` to push-to-talk voice dictation (`KeyF14` → `XF86Launch5`); Gamepad mode preserves stock game controls |
| External Expansion / Gaming | 🚧 Phase 4 | `steam`, `fex-emu`, `fex-emu-steam`, `retroarch`, and `ppsspp` are installed. `rp6-fex-mesa.service` mounts an x86_64/i686 Turnip + Freedreno overlay over `fex-emu-rootfs-arch` so `FEXBash vulkaninfo` exposes `Turnip Adreno (TM) 740` (Mesa `26.3.1`). Built-in mic verified (`peak=19143/32767`). Live Steam + `Proton Experimental (ARM64)` / `FEX-Emu` launch is verified across [**24 / 24** installed games](docs/tested-games.md) (22 out of the box with `STEAM_COMPAT_GRAPHICS_PROVIDER` and `~/.steam/sdk{64,32}`, plus per-game fixes for *Into the Breach* and *Hades II*; *Qunxia Survivor* / AppID `4957110` verified in-game at 60 FPS with Freedreno FD740 OpenGL 4.6, PipeWire 48 kHz audio, and cloud saves). Kernel `7.3.0-omarchy-rp6+ #6` includes `drm/msm` GPU recovery deadlock patches `0008`–`0009`. Decky Loader `v4.0.0` ARM64 (`plugin_loader.service`) and the standalone [RP6 Agent Doctor](https://github.com/tern/decky-agent-doctor) QAM debugging plugin (`25-phase4-decky-agent-doctor.sh`) are installed and verified live on a broken-launch test (`codex` diagnosed `WINEDLLOVERRIDES=opengl32=d` and restored boot). DP Alt Mode, DP0 audio, and 3.5mm headset are not verified |

## Handheld Big-Icon Launcher & Gaming Mode

- **`rp6.launcher` (Omarchy Shell Plugin)**: Press `Select` (desktop mode) or `SUPER + SHIFT + L`, tap the gamepad icon on the top bar, or tap the 4-tile icon on the dock to open the theme-synced big-icon overlay (`Apps`, `Gaming`, and `Controls` tabs). Navigate with D-Pad / left stick, `A`/`Enter` to launch, `L1`/`R1` to switch tabs, `B`/`Esc` to close, or tap directly.
- **Standalone Gamescope Gaming Mode (Phase 5, `26-phase5-gamescope-session.sh`)**: Keeps Omarchy's native `greetd` + `uwsm` + Plymouth flow and dispatches between **Omarchy desktop ↔ standalone DRM `gamescope` + `mangoapp` + Steam Gamepad UI** via `rp6-session-launcher` (defaults to desktop boot; change with `rp6-session-select set-default gamescope`; falls back to desktop after 2 consecutive short exits). Launch from the **Gaming Mode** tile in `rp6.launcher` or run `rp6-session-select gamescope` (switches InputPlumber via `rp6-input-mode gamescope` to the native **`deck-uhid`** (`28de:12f0`) Steam Deck target with `rp6-gamescope.yaml`, sets the `balanced` fan curve, and pins `linux_arm64_stable` so `-steamos3` does not downgrade to stale `steamdeck_stable`); select "Switch to Desktop" in Steam's power menu (`steamos-session-select`) or run `rp6-session-select desktop` to return cleanly (restoring `xbox-elite`). `rp6-gamescope.yaml` maps RP6's colored physical Nintendo face buttons (East=A Red, South=B Yellow, North=X Blue, West=Y Green) onto `deck-uhid` `a`/`b`/`x`/`y` so Steam displays `A 選擇 B 返回` when Steam's Nintendo layout toggle is **OFF**, while leaving Quick Access (`...`), `Select` (View), `L4`/`R4` paddles, and `RightStick` (R3) native. Also deploys `rp6-wifi-unpin-mac` (NM systemd drop-in + dispatcher + `22-rp6-wifi-mac.conf`) so Steam's `UpgradeInterfaceNameBoundActiveConnection` cannot pin saved Wi-Fi profiles to WCN7850's ephemeral per-boot MAC and `ath12k` scan MAC randomization stays disabled. Replace stock `mangohud` with `mangohud-rp6` (`pkgbuilds/mangohud-rp6/` + 10 patches in `patches/mangohud/`) so the Gamescope Performance Overlay (`mangoapp`) reports live Adreno `msm_dpu` GPU utilization/temp/devfreq clock (`3d00000.gpu`), `drm-resident-memory` VRAM, and `qcom-battmgr-bat` battery percentage/wattage (`current_now * voltage_now`)/remaining time (`time_to_empty_avg`), hides unsupported SM8550 per-rail CPU/GPU watt counters, and paces HUD redraws to 20 Hz to avoid redundant render passes and X11 round-trips. Override defaults (`ORIENTATION`, `REFRESH_RATE`, `FAN_MODE`, etc.) in `~/.config/rp6/gamescope-session.conf`.
- **RP6 Power Control (`27-phase5-decky-power-control.sh`)**: Decky Loader plugin (`decky/rp6-power-control/`) backed by the shared `rp6-power-mode` CLI and `rp6-power-restore.service`. Provides four SM8550 tiers (`eco` / `balanced` / `performance` / `max` controlling CPU `policy0/3/7`, GPU `3d00000.gpu`, and linked fan), independent fan override (`follow` / `quiet` / `balanced` / `performance` / `auto`), per-game profile auto-switching, live CPU/GPU/fan/battery telemetry, and boot persistence in `/var/lib/rp6/power-mode.json`.
- **`rp6-gaming-mode`**: In-desktop one-tap launcher for **Steam Big Picture**, **RetroArch**, and **PPSSPP** that hides the OSK, switches InputPlumber to `RP6 Nintendo Gamepad`, sets `rp6-fan-mode balanced`, and restores your previous desktop/fan mode on exit (or via `rp6-gaming-mode desktop`).
- **`rp6-ui-scale`**: Instantly toggles `DSI-1` between `1.5×` (`1280×720`) and `2.0×` (`960×540`) without disturbing rotation.
- **Screen Off & Auto Fan Switch (`rp6-screen-off`)**: Short-press the **Power key** (`XF86PowerOff`) or press **`SUPER + ALT + O`** (or tap the Dock icon) to turn off the display while keeping the system awake, automatically switching to `quiet` fan mode (`--fan-mode quiet`) and restoring `balanced` on wake (`--wake-fan-mode balanced`, with a `1.5 s` wake cooldown).
- **Idle Screen Off (`shell.json`)**: `rp6.launcher` watches `idle.screenOff` (seconds) in `~/.config/omarchy/shell.json` (e.g., `600` = 10 min) to invoke `rp6-screen-off` automatically without suspending; focused Steam games (`^steam_app_.*`) inhibit idle via `idle_inhibit = "focus"`.
- **Omarchy UI language**: `04-build-sd-image.sh` sets `/etc/locale.conf` to `zh_TW.UTF-8`, and `18-phase3-omarchy-polish.sh` seeds `~/.config/omarchy/language` to `zh-TW` when unset. On an existing install (or to switch languages anytime), run `omarchy language zh-TW` (or `omarchy language en` / `omarchy language list`).

### Steam / Proton Gaming Notes

- **Tested games list (`24 / 24` verified)**: See [docs/tested-games.md](docs/tested-games.md) for the full compatibility table across Proton ARM64 and FEX Linux games (22 launch out of the box with the global `STEAM_COMPAT_GRAPHICS_PROVIDER` and `~/.steam/sdk{64,32}` setup; *Into the Breach* requires forcing `Steam Linux Runtime 3.0 (sniper)`, and *Hades II* requires `VKD3D_FEATURE_LEVEL=12_1 %command%`).
- **Prefer Steam Big Picture (`rp6-gaming-mode steam`)**: `configs/omarchy-hypr/looknfeel.lua` floats and centers `^steam_app_.*` windows so fixed-aspect engines do not flicker, while matching `^Steam Big Picture (Mode|模式)$` with `tile = true`, `fullscreen = true`, and a `hl.on("window.active", ...)` re-fullscreen hook so exiting a game never leaves Big Picture as an oversized off-screen floating window (click the **Right Stick** / `Super+Shift+G` anytime to toggle gamepad/desktop input mode). Launching a game directly from desktop mode leaves the top bar covering the top ~43 px unless toggled fullscreen manually.
- **Gamepad & Steam Input**: `rp6-gaming-mode` switches InputPlumber to `RP6 Nintendo Gamepad` (Xbox controller). Games using Steam Input pass-through may show keyboard prompts until the first gamepad button press; if a game ignores pass-through input, enable Steam Input in its Steam Properties.
- **First-launch & post-update shader warmup**: Both `04-build-sd-image.sh` and `21-phase4-steam-fex.sh` generate `en_US.UTF-8` alongside `zh_TW.UTF-8` so `SteamLinuxRuntime_4-arm64` skips the 3–5 s `pv-locale-gen` penalty on every launch (~0.7 s container startup). On the very first launch (or after a major game update), Proton prefix setup and engine shader warmup still take extra time (e.g., Godot-based *Qunxia Survivor* shows a solid grey window for ~10–15 s followed by ~20–35 s compiling 138 shaders; subsequent launches enter at 60 FPS in ~7 s)—wait for warmup to finish instead of closing early.
- **Preserving local `looknfeel.lua` overrides**: Re-running `scripts/21-phase4-steam-fex.sh` overwrites `~/.config/hypr/looknfeel.lua` with `configs/omarchy-hypr/looknfeel.lua`. If your device has local additions there (such as `cursor = { no_hardware_cursors = true }`), keep a backup or add them to the repo copy before re-running.

### Decky Loader & RP6 Agent Doctor

- **Install & deploy**: Standalone plugin repository at [tern/decky-agent-doctor](https://github.com/tern/decky-agent-doctor). Running `./scripts/25-phase4-decky-agent-doctor.sh --host rp6` installs native ARM64 Decky Loader `v4.0.0`, enables Steam CEF remote debugging + `plugin_loader.service`, uses a sibling `../decky-agent-doctor` checkout (or clones it into `build/decky-agent-doctor`), and builds/deploys the plugin (pass `--plugin-dir <path>` to pick a local checkout or `--skip-build` to reuse `dist/index.js`).
- **In-game QAM workflow**: Inside Steam Big Picture, press Guide to open the Quick Access Menu (QAM) → Decky tab → **RP6 Agent Doctor** → pick the game and local AI agent (`auto` prefers `codex`; also detects `grok` and `agy`), optionally toggle `PROTON_LOG`, describe the symptom, and run diagnosis. The backend collects Steam/Proton/engine logs, locale/Vulkan/journal/coredump info, and mapped Hyprland window titles (to catch Wine error dialogs), then offers one-tap fixes (such as updating `LaunchOptions` via `SteamClient.Apps.SetAppLaunchOptions` with automatic backup/restore, or clearing shader cache).
- **Verified notes**: End-to-end tested on *Qunxia Survivor* (`4957110`) with injected `WINEDLLOVERRIDES=opengl32=d` (`Unable to initialize video driver` hang) — `codex` pinpointed the cause in ~18 s and applying the suggested Launch Options fix restored clean Freedreno FD740 OpenGL 4.6 boot. Note that `grok` can hit the 120 s timeout on full diagnostic bundles, and `agy` requires an interactive login session.

| Decky QAM Entry | RP6 Agent Doctor Panel (zh-TW UI) |
|---|---|
| <img src="docs/images/rp6-decky-qam.png" width="440" alt="RP6 Agent Doctor entry inside the Steam Big Picture Decky QAM tab"> | <img src="docs/images/rp6-decky-doctor-panel.png" width="440" alt="RP6 Agent Doctor plugin panel inside Steam Big Picture"> |

### RP6 Power Control (Four-Tier Performance Decky Plugin)

- **Install & deploy**: Maintained in-repo at [decky/rp6-power-control/](decky/rp6-power-control/README.md) (see the plugin README for the full SM8550 profile table and CLI reference). Run `./scripts/27-phase5-decky-power-control.sh --host rp6` to build and deploy the plugin, shared `rp6-power-mode` CLI, and `rp6-power-restore.service`.
- **In-game QAM controls**: Open Quick Access Menu → Decky tab → **RP6 Power Control** to adjust the 4-tier slider (**Eco** `1459/1785/1843` + GPU `475 MHz` / **Balanced** `1555/2054/2092` + GPU `615 MHz` / **Performance** `1785/2323/2476` + GPU `680 MHz` / **Max** `2016/2803/3187` + GPU `680 MHz performance`), override the fan mode (`follow` / `quiet` / `balanced` / `performance` / `auto`), toggle **per-game profiles**, and inspect live CPU/GPU/fan/battery telemetry (2 s refresh).

| Decky QAM Entry | RP6 Power Control Panel (zh-TW UI) |
|---|---|
| <img src="docs/images/rp6-decky-power-qam.png" width="440" alt="RP6 Power Control entry inside the Steam Big Picture Decky QAM tab"> | <img src="docs/images/rp6-decky-power-panel.png" width="440" alt="RP6 Power Control plugin panel showing four-tier slider, fan override, and live telemetry"> |

<p align="center">
  <img src="docs/images/rp6-launcher.png" width="760" alt="RP6 big-icon handheld launcher overlay">
</p>

| Scale `1.5×` (`1280×720` — More Content) | Scale `2.0×` (`960×540` — Larger Handheld Text) |
|---|---|
| <img src="docs/images/rp6-agent-scale-15x.png" width="440" alt="RP6 running Agent window at 1.5x scale"> | <img src="docs/images/rp6-agent-scale-2x.png" width="440" alt="RP6 running Agent window at 2.0x scale"> |

## On-Screen Keyboard (Squeekboard + Fcitx5)

- **Three input methods & touch candidate bar**: Tap the action-row `IME` key or bottom globe key (`rp6-ime-toggle` + `fcitx5`) to cycle **English (US)** → **Daqian Zhuyin (`fcitx5-rime` `bopomofo_tw`, live auto-candidates & 1-tap selection)** → **Array 30 (`fcitx5-array`)**, with both standard and `terminal/` layouts. A docked `gtk-layer-shell` Kimpanel bar (`rp6-ime-candidates`) renders large touch-friendly candidates and `◀`/`▶` paging directly above the keyboard without stealing focus.
- **Split thumb mode (default) & centered toggle**: Split mode places left/right halves flush with the screen edges (`470 + 320 gap + 470` across `1280×270`) for comfortable handheld thumb reach. Tap **`置中` / `雙手`** (`rp6-osk-layout`) to switch instantly between split and centered modes across all three languages.
- **Omarchy theme integration**: `rp6-keyboard-theme` (and its `theme-set.d` hook) styles Squeekboard automatically from the active `colors.toml` and monospace font. Action-row keys use device-scoped `F8`–`F12` bindings (`keymap_idx = 0`) so Hyprland + `fcitx5` never cache a mismatched XKB keymap.

| Layout | Split Thumb Mode (Default) | Centered Mode |
|---|---|---|
| **English (US)** | <img src="docs/images/rp6-osk-split-en.png" width="440" alt="English split thumb keyboard"> | <img src="docs/images/rp6-osk-center-en.png" width="440" alt="English centered keyboard"> |
| **Zhuyin (大千注音)** | <img src="docs/images/rp6-osk-split-zhuyin.png" width="440" alt="Zhuyin split thumb keyboard"> | <img src="docs/images/rp6-osk-center-zhuyin.png" width="440" alt="Zhuyin centered keyboard"> |
| **Array 30 (行列30)** | <img src="docs/images/rp6-osk-split-array.png" width="440" alt="Array 30 split thumb keyboard"> | <img src="docs/images/rp6-osk-center-array.png" width="440" alt="Array 30 centered keyboard"> |

| Zhuyin Touch Candidate Bar (Rime `bopomofo_tw`) | Array 30 Touch Candidate Bar (`fcitx5-array`) |
|---|---|
| <img src="docs/images/rp6-osk-candidates-zhuyin.png" width="440" alt="Zhuyin touch candidate bar showing 你好"> | <img src="docs/images/rp6-osk-candidates-array.png" width="440" alt="Array 30 touch candidate bar showing 溫 and 渭"> |

## Chinese Voice Input & Read-Aloud

Full research report: [docs/rp6-zh-voice-io-report.html](docs/rp6-zh-voice-io-report.html)

- **Voice input / STT (`rp6-voice-input` + `voxtype-bin 1.4.0`)**: Hold the top-right **`Start`** button in desktop mode (mapped via InputPlumber `KeyF14` → XKB `XF86Launch5`) or press `SUPER + SHIFT + V` to toggle. Uses CPU-only `SenseVoiceSmall-Q8_0.gguf` (`neon-i8mm`, no Vulkan; `architecture = "sensevoice"`), stops active TTS playback and hides Squeekboard on start, strips `<|...|>` metadata tags, runs a single `opencc -c s2twp.json` pass via `rp6-voice-postprocess`, and pastes through the clipboard with auto-restore. Gamepad mode keeps `Start` unchanged for games.
- **Read-aloud / TTS (`rp6-tts`)**: Press `SUPER + SHIFT + R` (or launch **Read Aloud (RP6 TTS)** from the App Grid) to read the primary selection or clipboard; press again to stop immediately. Uses `edge-tts >= 7.4.3` Taiwan Mandarin voices (`zh-TW-HsiaoChenNeural`, fallback `zh-TW-YunJheNeural`) via `mpv` when online, and automatically falls back to offline `sherpa-onnx v2.0.4` + `matcha-icefall-zh-baker` + `vocos-22khz-univ.onnx` via `pw-play`.
- **Optional fan noise suppression**: `overlay/etc/pipewire/pipewire.conf.d/90-rp6-rnnoise.conf` exposes a 48 kHz **`RNNoise Denoiser Microphone`** (`rp6_rnnoise_source`) without altering the default microphone source.

<p align="center">
  <img src="docs/images/rp6-voice-dictation.png" width="760" alt="RP6 active voice dictation recording OSD over Agent window">
</p>

Live capture while holding the top-right **`Start`** button in desktop mode (`2.0×` scale): the Voxtype Quickshell recording OSD (`gguf · SenseVoiceSmall-Q8_0.gguf`) and notification overlay appear directly over the Agent window.

## Architecture & Kernel Patches

- **Userspace base**: clean `pacstrap` + official Omarchy aarch64 (`edge`) repositories
  - `[omarchy]`: `https://pkgs.omarchy.org/edge/$arch`
  - `[core]`/`[extra]`/`[alarm]`/`[aur]`: `https://arm-mirror.omarchy.org/$arch/$repo`
- **Kernel**: `RetroidPocket/linux` (`retroidpocket/v7.3`) layered with `configs/kernel-rp6.fragment` and **11 verified patches** in `patches/kernel/` (applied idempotently by `scripts/02-build-kernel.sh`):
  1. `0001-iommu-arm-smmu-qcom-add-sm8550-mdss-identity-domain.patch` — Add `qcom,sm8550-mdss` identity domain to avoid MDSS IOMMU context faults
  2. `0002-clk-qcom-dispcc-sm8550-enable-parent-for-mdp-rcg.patch` — Enable `CLK_OPS_PARENT_ENABLE` for `disp_cc_mdss_mdp_clk_src`
  3. `0003-drm-msm-dpu-reset-dsc-cmn-main-cnf-on-disable.patch` — Clear `DSC_CMN_MAIN_CNF` when disabling DSC 1.2
  4. `0004-drm-msm-dsi-reparent-byte-pixel-src-to-xo-on-disable.patch` — Reparent byte/pixel clock sources back to XO on DSI disable
  5. `0005-drm-msm-dsi-phy-7nm-init-pll-system-muxes-on-enable.patch` — Fix Linux 7.3 regression (`cb55f39bf7b1`) by initializing `REG_DSI_7nm_PHY_PLL_SYSTEM_MUXES` on PLL enable
  6. `0006-drm-panel-vtdr6130-align-rp6-init-with-armada.patch` — Align Visionox VTDR6130 init sequence and delays with Armada
  7. `0007-arm64-dts-qcom-rp6-add-back-paddle-keys.patch` — Expose M1/M2 as gpio-keys, matching Armada OS
  8. `0008-drm-msm-avoid-fault-coredump-deadlock-during-recovery.patch` — Fix AB-BA deadlock between `recover_worker()` and `adreno_fault_handler()` on `gpu->lock` / `fault_coredump_done`
  9. `0009-drm-msm-free-crash-state-asynchronously.patch` — Defer `msm_gpu_crashstate_put()` to `system_dfl_wq` to avoid recursive `gpu->lock` deadlock in `dev_coredumpm()`
  10. `0010-HID-uhid-read-the-output-queue-under-qlock.patch` — Read `uhid->outq[uhid->tail]` under `uhid->qlock` to prevent ARM64 SM8550 NULL dereference oops with virtual `deck-uhid`
  11. `0011-HID-steam-support-the-InputPlumber-steam-deck.patch` — Bind `hid-steam` to InputPlumber's virtual Steam Deck ID (`28de:12f0`)
  - Panel rails in `qcs8550-retroidpocket-rp6.dts` stay without `regulator-boot-on`, so a cold boot still power-cycles the panel. Patch 0007 only adds the back-paddle gpio-keys.
- **Audio**: `RetroidPocket/audioreach-topology` (`retroidpocket/v1.0.5`) builds `SM8550-RetroidPocket-I2S-tplg.bin` + SM8550 RetroidPocket UCM2 configs from `RetroidPocket/alsa-ucm-conf` (`retroidpocket/v1.2.16`); `snd-soc-aw88166` is loaded via `/etc/modules-load.d/rp6-audio.conf`.
- **Omarchy boot protection**: `/etc/pacman.d/hooks/90-omarchy-boot-splash.hook` and `91-omarchy-initcpio-rebuild.hook` are masked to `/dev/null`, and `overlay/etc/mkinitcpio.conf.d/zz-rp6-hooks.conf` pins `HOOKS` and `COMPRESSION="zstd"` to prevent overwriting the RP6 GRUB/initramfs.

## Repository Structure

```text
omarchy-rp6/
├── .github/workflows/lint.yml         # CI checks for scripts, configs, PKGBUILDs, and firmware guards
├── docs/
│   ├── AGY-HANDOFF*.md                # Hardware verification log and development handoff (en / zh-TW / zh-CN)
│   ├── omarchy-rp6-porting-plan*.md   # Full porting plan (en / zh-TW / zh-CN)
│   ├── rp6-live-probe.txt             # Read-only probe dump from stock / Armada OS
│   ├── rp6-zh-voice-io-report.html    # Chinese voice I/O (STT/TTS) research report
│   ├── tested-games*.md               # Tested Steam games compatibility list (en / zh-TW / zh-CN)
│   └── images/                        # rp6-omarchy.png, rp6-launcher.png, rp6-agent-scale-{15x,2x}.png, rp6-voice-dictation.png, rp6-decky-{qam,doctor-panel,power-qam,power-panel}.png, rp6-osk-{split,center}-{en,zhuyin,array}.png, rp6-osk-candidates-{zhuyin,array}.png
├── configs/
│   ├── grub-rp6.cfg                   # Non-destructive UEFI GRUB config (with Safe Debug)
│   ├── hyprland-rp6.lua               # Phase 2 standalone Hyprland 0.57+ Lua config
│   ├── kernel-rp6.fragment            # RP6 / QCS8550 Kconfig fragment
│   ├── mkinitcpio-rp6.conf            # Required initramfs modules
│   ├── pacman-rp6-edge.conf           # Omarchy aarch64 edge repository config
│   ├── omarchy-hypr/                  # Omarchy 4.6.3 handheld overrides (monitors/input/looknfeel/autostart/bindings.lua)
│   └── polkit/                        # Polkit rules (kept outside overlay to preserve 0750 root:polkitd)
│       ├── 50-rp6-inputplumber.rules  # Allow wheel/input to call InputPlumber LoadProfilePath & SetTargetDevices
│       ├── 50-rp6-networkmanager.rules # Allow wheel to manage NetworkManager
│       └── 50-rp6-suspend.rules        # Allow wheel to suspend via systemd
├── decky/
│   └── rp6-power-control/             # Decky plugin: 4-tier power profiles, fan override & per-game profiles
├── overlay/
│   ├── etc/NetworkManager/
│   │   ├── conf.d/22-rp6-wifi-mac.conf # Disable ath12k scan MAC randomization & set dhcp-timeout=10
│   │   └── dispatcher.d/10-rp6-wifi-unpin-mac # Clear Steam-pinned boot MAC on Wi-Fi up
│   ├── etc/environment.d/
│   │   ├── 20-rp6-mesa-cache.conf    # Raise Mesa Turnip/Freedreno disk shader cache to 8G
│   │   └── 60-rp6-fex.conf           # Point fex-compat-tool at RP6 Turnip provider
│   ├── etc/gamemode.ini              # Safe GameMode config (renice/ioprio only; preserves rp6-power-mode)
│   ├── etc/greetd/
│   │   ├── config.toml                # greetd autologin template (actual user filled in by script)
│   │   └── config-gamescope.toml      # Phase 5 Gamescope/desktop session dispatcher template
│   ├── etc/inputplumber/              # RP6 device config and desktop/gamepad/gamescope profiles
│   ├── etc/mkinitcpio.conf.d/zz-rp6-hooks.conf
│   ├── etc/modprobe.d/rp6-hid-steam.conf # Disable hid-steam lizard mode for virtual deck-uhid
│   ├── etc/modules-load.d/
│   │   ├── rp6-audio.conf
│   │   └── rp6-gaming.conf           # Load kernel ntsync driver for Proton/Wine 10+
│   ├── etc/nftables.d/rp6-mirror-only.nft # Restrict wayvnc TCP/5900 to USB-C and Tailscale
│   ├── etc/pipewire/
│   │   ├── pipewire.conf.d/90-rp6-rnnoise.conf # Optional 48 kHz RNNoise virtual mic source
│   │   └── pipewire-pulse.conf.d/99-rp6-gaming-buffers.conf # Anti-crackling PulseAudio buffer floor
│   ├── etc/sudoers.d/50-rp6-session-restart # Allow wheel to run rp6-session-restart for session switching
│   ├── etc/sysctl.d/99-rp6-zram.conf  # zram VM tuning (swappiness=180, page-cluster=0)
│   ├── etc/systemd/journald.conf.d/50-rp6-size.conf # Bound journal to 64M / 14day
│   ├── etc/systemd/sleep.conf.d/10-rp6-s2idle.conf
│   ├── etc/systemd/system/
│   │   ├── NetworkManager.service.d/rp6-wifi-unpin-mac.conf # Unpin stale Wi-Fi MACs before NM starts
│   │   ├── rp6-bt-bdaddr.service
│   │   ├── rp6-fand.service
│   │   ├── rp6-fex-mesa.service
│   │   ├── rp6-mirror-firewall.service
│   │   ├── rp6-power-restore.service
│   │   └── rp6-usb-gadget.service
│   ├── etc/systemd/user/
│   │   ├── rp6-backlight.service
│   │   └── rp6-ime-candidates.service
│   ├── etc/systemd/zram-generator.conf
│   ├── etc/tmpfiles.d/10-rp6-s2idle.conf
│   ├── etc/udev/rules.d/
│   │   ├── 60-rp6-io-scheduler.rules # Kyber + 2048 KB read-ahead on microSD (skips UFS)
│   │   ├── 60-rp6-ntsync.rules       # Allow unprivileged Proton/Wine access to /dev/ntsync
│   │   ├── 70-rp6-deck-uhid.rules     # Grant input/uaccess access to 28de:12f0 hidraw
│   │   ├── 90-rp6-backlight.rules
│   │   ├── 90-rp6-iio.rules
│   │   └── 99-rp6-gamepad.rules
│   ├── usr/lib/systemd/system-sleep/
│   │   ├── rp6-rgb-sleep              # Turn off thumbstick RGB on s2idle suspend and restore on resume
│   │   └── rp6-s2idle-cpuidle         # Disable cpuidle state1 across s2idle suspend/resume
│   ├── usr/local/bin/                 # Handheld helpers (rp6-backlight, rp6-fan-mode, rp6-fan-status, rp6-gamescope-session, rp6-ime-*, rp6-input-mode, rp6-keyboard-theme, rp6-mirror, rp6-osk-*, rp6-power-mode, rp6-powerbuttond, rp6-rgb, rp6-screen-off, rp6-session-*, rp6-tts, rp6-voice-*, steamos-session-select)
│   ├── usr/local/sbin/
│   │   ├── rp6-bt-bdaddr.sh           # Generate persistent locally administered BD_ADDR for WCN7850 hci0 (with retry)
│   │   ├── rp6-fand                   # PWM fan curve daemon with 3C hysteresis & safe release
│   │   ├── rp6-fex-mesa-setup         # Mount x86_64/i686 Turnip + Freedreno overlay for FEX
│   │   ├── rp6-session-restart        # Stop greetd, wait for compositor to release DRM, then restart
│   │   ├── rp6-usb-gadget.sh          # Set up USB-C ECM debug interface (172.16.42.1/24)
│   │   └── rp6-wifi-unpin-mac         # Strip ephemeral WCN7850 boot MAC locks from NM Wi-Fi profiles
│   └── usr/local/share/
│       ├── applications/              # rp6-gamescope-mode.desktop, rp6-screen-off.desktop, rp6-tts.desktop
│       ├── icons/rp6-screen-off.svg
│       └── rp6/                       # Theme hook, Rime Zhuyin config, Voxtype template, and 12 Squeekboard layouts
├── patches/
│   ├── kernel/                        # 11 hardware-verified kernel patches for RP6
│   └── mangohud/                      # 10 MangoHud 0.8.4 patches for Adreno msm_dpu, VRAM, qcom-battmgr-bat & 20 Hz redraw pacing
├── pkgbuilds/
│   ├── linux-omarchy-rp6/             # PKGBUILD + symlinks to kernel-rp6.fragment & patches/kernel/*
│   ├── mangohud-rp6/                  # PKGBUILD + symlinks to patches/mangohud/*
│   └── rp6-audio-config/PKGBUILD
└── scripts/
    ├── 00-probe-rp6.sh                # Read-only probe of running Armada OS (ssh rp6)
    ├── 01-extract-firmware.sh         # Extract proprietary firmware and write SHA256SUMS
    ├── 02-build-kernel.sh             # Apply patches and cross-compile kernel, modules, and rp6.dtb
    ├── 03-build-audio.sh              # Build AudioReach topology + UCM2
    ├── 04-build-sd-image.sh           # Build microSD .img via pacstrap + qemu-aarch64-static
    ├── 05-flash-sd.sh                 # Safe image flashing script with confirmation prompt
    ├── 06-sync-sd-boot.sh             # Offline sync of microSD boot files (helper)
    ├── 07-rebuild-and-sync-sd.sh      # Rebuild kernel and offline-sync microSD (helper)
    ├── 09-usb-ssh-rp6.sh              # Configure host USB-C ECM (172.16.42.2/24) and open SSH
    ├── 11-finalize-rp6-phase1.sh      # Phase 1 cleanup of temporary diagnostics and GRUB/DTB update
    ├── 12-phase2-bootstrap.sh         # Sync time, connect Wi-Fi 7, enable Omarchy edge, and install Hyprland
    ├── 13-phase2-launch-hyprland.sh   # Launch/stop Hyprland test session on tty1 via systemd-run
    ├── 14-phase2-test-input.sh        # Verify raw touch/gamepad events with evtest
    ├── 15-phase3-audio-bt.sh          # Load/persist aw88166 and install PipeWire/WirePlumber/BlueZ
    ├── 16-phase3-bt-polish.sh         # Install rtkit/upower, deploy rp6-bt-bdaddr and volume/brightness keys
    ├── 17-phase3-omarchy-desktop.sh   # Protect boot hooks and install full Omarchy 4.6.3 + greetd
    ├── 18-phase3-omarchy-polish.sh    # Complete/verify runtime packages, polkit, migration baseline, and reboot check
    ├── 19-phase4-expand-rootfs.sh     # Online safe expansion of microSD OMARCHY_ROOT to full capacity
    ├── 20-phase4-handheld-ux.sh       # OSK, InputPlumber desktop mode, s2idle helper, fan status
    ├── 21-phase4-steam-fex.sh         # Native 4 KiB Steam + FEX-Emu (optional RetroArch / PPSSPP)
    ├── 22-phase4-verify-peripherals.sh # DP Alt Mode, headset/mic, and s2idle checks
    ├── 23-mirror-rp6.sh                # Opt-in wayvnc mirroring over USB-C or Tailscale
    ├── 24-phase4-voice-io.sh           # Chinese voice I/O (voxtype SenseVoice, rp6-tts, RNNoise)
    ├── 25-phase4-decky-agent-doctor.sh # Install Decky Loader v4.0.0 ARM64 and deploy RP6 Agent Doctor plugin
    ├── 26-phase5-gamescope-session.sh # Deploy standalone DRM Gamescope Gaming Mode session switching
    ├── 27-phase5-decky-power-control.sh # Build and deploy RP6 Power Control Decky plugin + rp6-power-mode/rp6-rgb
    └── 28-phase5-gaming-polish.sh     # Deploy NTSync, shader cache, Pulse buffers, gamemode, powerbuttond & RGB
```

## Prerequisites (x86_64 Arch / Omarchy Host)

```bash
sudo pacman -S --needed bc arch-install-scripts qemu-user-static cmake alsa-utils m4 dtc pahole flex bison openssl parted dosfstools btrfs-progs
```

An `aarch64-linux-gnu-gcc` cross-compiler is required (for example, Arch's `aarch64-linux-gnu-gcc` package or the Arm GNU Toolchain).

## Full Build & Deployment Workflow

> All SSH/deployment scripts default to the host's `$USER` as the RP6 username. If your RP6 uses a different username, prefix commands with `RP6_USER=<username>`.

### Phase 1: Build and Flash a Bootable microSD Image

Once passwordless `ssh rp6` reaches the stock / Armada OS installation, run:

```bash
# 1. Read-only probe and update docs/rp6-live-probe.txt
./scripts/00-probe-rp6.sh

# 2. Extract proprietary firmware from the device into firmware-staging/
./scripts/01-extract-firmware.sh --from-ssh rp6

# 3. Build AudioReach topology and UCM2
./scripts/03-build-audio.sh

# 4. Cross-compile kernel, modules, and qcs8550-retroidpocket-rp6.dtb
./scripts/02-build-kernel.sh

# 5. Build the Phase 1 microSD image (ext4 by default; pass --fs btrfs for Btrfs)
#    --setup-user injects ~/.ssh/id_ed25519.pub and prompts for account password (optional: --user <name>)
./scripts/04-build-sd-image.sh --setup-user

# 6. Verify the target microSD device with lsblk before flashing
./scripts/05-flash-sd.sh build/omarchy-rp6-phase1.img /dev/sdX
```

Insert the microSD card into the RP6, hold `VOL−` to enter the stock UEFI menu, and boot from microSD.

### Phases 2–5: Deploy Full Omarchy 4.6.3 Desktop, Expand Rootfs & Gaming Mode

Connect the host to the RP6 over USB-C (`172.16.42.1`) and run in order:

```bash
# Phase 2: Time sync, Wi-Fi 7 connection, Omarchy edge repo, and Hyprland
./scripts/12-phase2-bootstrap.sh

# Phase 3A: AudioReach/aw88166 stereo speakers, PipeWire, Bluetooth 5.4, rtkit, and upower
./scripts/15-phase3-audio-bt.sh
./scripts/16-phase3-bt-polish.sh

# Phase 3B: Full native Omarchy 4.6.3, greetd autologin, runtime packages, and boot hook protection
./scripts/17-phase3-omarchy-desktop.sh
./scripts/18-phase3-omarchy-polish.sh --reboot

# Phase 4A: Online expansion of microSD OMARCHY_ROOT to full capacity (supports --dry-run and --host <ip>)
./scripts/19-phase4-expand-rootfs.sh

# Phase 4B–5 are deployed on this unit. Still open: tune the fan curve
# and run the DP / headset checks.
# ./scripts/20-phase4-handheld-ux.sh
# ./scripts/21-phase4-steam-fex.sh
# ./scripts/22-phase4-verify-peripherals.sh --host <wifi-ip>
# ./scripts/24-phase4-voice-io.sh --host rp6
# ./scripts/25-phase4-decky-agent-doctor.sh --host rp6
# ./scripts/26-phase5-gamescope-session.sh --host rp6
```

## Important Safety Notes & Acknowledgments

- **Never write to internal storage**: There is no public QFIL/EDL unbrick package for the RP6. Do not write to internal UFS, `abl_a`, or `abl_b`.
- **No proprietary firmware included**: `firmware-staging/`, `build/`, `repo/`, and `*.mbn`/`*.bin`/`*.tlv`/`*.fw`/`*.tplg`/`*.img` are listed in `.gitignore`. Always extract firmware from your own device.
- **Do not share personalized images**: Images built with `--setup-user` contain your SSH public key and password hash.
- **Acknowledgments**: [Omarchy](https://github.com/omacom/omarchy), [RetroidPocket](https://github.com/RetroidPocket), the Armada OS / ROCKNIX community, and Arch Linux ARM.

## License

Scripts, configs, PKGBUILDs, and documentation in this repository are licensed under the [MIT License](LICENSE). Kernel patches in `patches/kernel/` are licensed under GPL-2.0 to match the Linux kernel. Referenced upstream projects and proprietary firmware remain subject to their respective license terms.
