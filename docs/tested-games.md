# Tested Steam Games | Omarchy on Retroid Pocket 6

**English** | [繁體中文](tested-games.zh-TW.md) | [简体中文](tested-games.zh-CN.md)

Last tested: **2026-12-31** — **24 / 24** installed Steam games launch on Retroid Pocket 6 (**22** out of the box after global RP6 FEX prerequisites, **2** requiring per-game tweaks).

## Test Environment

| Component | Version / Details |
|---|---|
| Device | Retroid Pocket 6 (`QCS8550` / Adreno 740, `aarch64`, 4 KiB pages) |
| OS / Kernel | Omarchy `4.6.3`, `7.3.0-omarchy-rp6+`, Hyprland `0.57+` |
| Graphics | Mesa Turnip / Freedreno `26.3.2`–`26.3.3` (`FD740`) |
| Steam / Runtimes | Native ARM64 Steam, `Proton Experimental (ARM64)`, `Proton 11.0 (ARM64)`, `SteamLinuxRuntime_4-arm64` |
| x86 Linux Layer | `FEX-Emu` (`fex-compat-tool`) + `SteamLinuxRuntime_sniper` / `soldier` (`scout-on-soldier`) |

## Verification Scope & Status Legend

- **✅ Playable**: Full in-game gameplay, PipeWire audio, and framerate verified on hardware.
- **✅ Launch Verified**: Window opened cleanly and remained alive for `≥ 8–15 s` with no error dialogs (some games were captured on an early solid-black loading frame at `8 s` with healthy RSS; in-game FPS and controller feel were not benchmarked yet).
- **🔧 Tweak Required**: Launches cleanly after applying a single per-game Steam Compatibility Tool or Launch Options override.

## Global Prerequisites

These are already automated by [scripts/21-phase4-steam-fex.sh](../scripts/21-phase4-steam-fex.sh) and [overlay/etc/environment.d/60-rp6-fex.conf](../overlay/etc/environment.d/60-rp6-fex.conf) (commit `639055b`):

1. **`STEAM_COMPAT_GRAPHICS_PROVIDER=/usr/share/guestos/rp6-fex-mesa/graphics_provider.json`** in `/etc/environment.d/60-rp6-fex.conf`. Steam's `fex-compat-tool` reads this variable (it ignores `AURORA_FEX_GRAPHICS_PROVIDER`). Required for x86-64 Linux games under FEX (`413150`, `985890`, `1030300`, `1637320`, `1942280`).
2. **`~/.steam/sdk64` → `~/.local/share/Steam/linux64`** and **`~/.steam/sdk32` → `~/.local/share/Steam/linux32`** symlinks. ARM64 Steam only creates `~/.steam/sdkarm64`, which causes x86-64 Linux games (e.g., *Astral Ascent* `1280930`) to fail loading `steamclient.so`.
3. **`en_US.UTF-8` locale** generated alongside `zh_TW.UTF-8` to avoid the 3–5 s `pv-locale-gen` penalty inside `SteamLinuxRuntime_4-arm64`.

## Tested Games (24 / 24)

| Game | AppID | Runtime / Layer | Status | Per-Game Tweak | Launch Time / RSS & Notes |
|---|---|---|---|---|---|
| Astral Ascent | `1280930` | Linux x86-64 (`SteamLinuxRuntime_sniper` + FEX) | ✅ Launch Verified | None (global symlink) | `26.4s` / `1473.2 MB`; `Loading...` splash verified. Requires global `~/.steam/sdk64` symlink. |
| Balatro | `2379780` | `Proton Experimental (ARM64)` | ✅ Launch Verified | None | `22.6s` / `564.9 MB`; first launch ran `iscriptevaluator.exe`. |
| BALL x PIT | `2062430` | `Proton Experimental (ARM64)` | ✅ Launch Verified | None | `26.5s` / `1274.4 MB`. |
| BlazBlue Centralfiction | `586140` | `Proton Experimental (ARM64)` | ✅ Launch Verified | None | `20.5s` / `612.1 MB`. |
| Brotato | `1942280` | Linux x86-64 (`SteamLinuxRuntime_sniper` + FEX) | ✅ Launch Verified | None (global env) | `12.3s` / `590.1 MB`; requires global `STEAM_COMPAT_GRAPHICS_PROVIDER`. |
| Dispatch | `2592160` | `Proton Experimental (ARM64)` | ✅ Launch Verified | None | `76.0s` / `1030.2 MB`; first launch ran `iscriptevaluator.exe`. |
| Dome Keeper | `1637320` | Linux x86-64 (FEX) | ✅ Launch Verified | None (global env) | `18.5s` / `761.0 MB`; requires global `STEAM_COMPAT_GRAPHICS_PROVIDER`. |
| GUILTY GEAR -STRIVE- | `1384160` | `Proton Experimental (ARM64)` | ✅ Launch Verified | None | `84.4s` / `1247.8 MB`; first launch ran `iscriptevaluator.exe`; early black loading frame at `8 s`, no error dialog. |
| Guns, Gore & Cannoli | `322210` | `Proton Experimental (ARM64)` | ✅ Launch Verified | None | `24.6s` / `453.9 MB`. |
| Guns, Gore and Cannoli 2 | `525510` | `Proton Experimental (ARM64)` | ✅ Launch Verified | None | `20.4s` / `517.8 MB`. |
| Hades | `1145360` | `Proton Experimental (ARM64)` | ✅ Launch Verified | None | `16.2s` / `557.9 MB`; choose `DirectX - Default` in Steam launch prompt; laurel loading bar verified. |
| Hades II | `1145350` | `Proton Experimental (ARM64)` | 🔧 Tweak Required | `VKD3D_FEATURE_LEVEL=12_1 %command%` | `89.0s` / `957.1 MB`; Supergiant Games logo + loading bar verified. See notes below. |
| Hollow Knight | `367520` | `Proton 11.0 (ARM64)` | ✅ Launch Verified | None | `40.7s` / `705.1 MB`; early black loading frame at `8 s`, no error dialog. |
| Hollow Knight: Silksong | `1030300` | Linux x86-64 (FEX) | ✅ Launch Verified | None (global env) | `24.7s` / `832.0 MB`; requires global `STEAM_COMPAT_GRAPHICS_PROVIDER`; early black loading frame at `8 s`, no error dialog. |
| Into the Breach | `590380` | Linux x86-64 (`SteamLinuxRuntime_sniper` + FEX) | 🔧 Tweak Required | Force Compatibility → `Steam Linux Runtime 3.0 (sniper)` | `10.1s` / `328.9 MB`; pixel-art `LOADING` bar verified. See notes below. |
| Nine Parchments | `471550` | `Proton Experimental (ARM64)` | ✅ Launch Verified | None | `66.7s` / `970.5 MB`; first launch runs `iscriptevaluator.exe`; splash artwork verified. |
| Palworld | `1623730` | `Proton Experimental (ARM64)` | ✅ Launch Verified | None | `100.2s` / `1175.5 MB`; choose standard (non-DX12) launch option; early black UE5 loading frame at `8 s`, no error dialog. |
| SHINOBI: Art of Vengeance | `2361770` | `Proton Experimental (ARM64)` | ✅ Launch Verified | None | `44.9s` / `1103.0 MB`; bottom-right ninja loading icon verified. |
| Sid Meier's Civilization VI | `289070` | Linux x86-64 (FEX + `soldier`/`scout`) | ✅ Launch Verified | None | `22.3s` / `768.6 MB`; `LOADING, Please Wait...` verified. |
| Stardew Valley | `413150` | Linux x86-64 (FEX) | ✅ Launch Verified | None (global env) | `36.9s` / `1077.3 MB`; requires global `STEAM_COMPAT_GRAPHICS_PROVIDER`. |
| Streets of Rage 4 | `985890` | Linux x86-64 (FEX) | ✅ Launch Verified | None (global env) | `16.4s` / `701.0 MB`; requires global `STEAM_COMPAT_GRAPHICS_PROVIDER`; early black loading frame at `8 s`, no error dialog. |
| Tetris Effect: Connected | `1003590` | `Proton Experimental (ARM64)` | ✅ Launch Verified | None | `97.1s` / `1007.7 MB`; choose standard (non-VR) launch option; black loading window at `8 s`, no error dialog. |
| Yield! Fall of Rome | `1561960` | `Proton Experimental (ARM64)` | ✅ Launch Verified | None | `8.2s` / `662.8 MB`; white splash fade-in verified. |
| 群侠传：幸存者 (*Qunxia Survivor*) | `4957110` | `Proton Experimental (ARM64)` | ✅ Playable | None | `10.2s` / `838.1 MB`; verified in-game at 60 FPS via Freedreno FD740 OpenGL 4.6, PipeWire 48 kHz audio & cloud saves. |

## Per-Game Fix Details & Notes

### Into the Breach (`590380`)
- **Symptom**: Exits immediately (`exit code 0`) with no window.
- **Root cause**: Steam mapped the x86-64 Linux `Breach` ELF to `native` without wrapping it in `FEX-Emu`.
- **Fix**: Open **Properties → Compatibility** in Steam, enable **Force the use of a specific Steam Play compatibility tool**, and select **`Steam Linux Runtime 3.0 (sniper)`** (stored in `config.vdf` as `SteamLinuxRuntime_sniper`).

### Hades II (`1145350`)
- **Symptom**: Shows a small `#32770` Wine error dialog (mojibake text) and stays at ~`278 MB` RSS.
- **Root cause**: `Hades2.exe` uses a D3D12-only renderer, and `vkd3d-proton` rejected feature levels `0xc100` / `0xc000` on Turnip Adreno 740 (Mesa `26.3.3`), reporting `No available D3D12 adapter found`.
- **Fix**: Open **Properties → General → Launch Options** in Steam and set:
  ```text
  VKD3D_FEATURE_LEVEL=12_1 %command%
  ```
  After setting this, the game boots cleanly past the error dialog to the **Supergiant Games** logo and loading bar (`957.1 MB` RSS).

### General Tips
- **Wait for first-launch setup**: Larger Proton / Unreal / D3D12 games (`471550`, `1003590`, `1145350`, `1384160`, `1623730`, `2592160`) often spend **60–110 s** running `iscriptevaluator.exe` and shader warmup before opening a window—do not close them early.
- **Launch prompts in Steam Big Picture**: Games with multiple launch options (*Hades*, *Palworld*, *Tetris Effect: Connected*) pause at a launch selector dialog; pick the default non-VR / non-DX12 option.
- **Debugging new failures**: Use the standalone **RP6 Agent Doctor** Decky plugin ([tern/decky-agent-doctor](https://github.com/tern/decky-agent-doctor)), which collects Steam/Proton/engine logs and diagnoses root causes with local AI agents (`codex` recommended).
- **Stability note**: Before this test run, an isolated AB-BA kernel GPU recovery deadlock occurred (`gpu-worker` holding `gpu->lock` in `a6xx_gmu_set_oob` while `irq/23-arm-smmu` waited on `gpu->lock` after clearing `fault_coredump_done`). Zero GPU deadlocks or OOM events occurred during the 24-game run, and the deadlock has since been fixed at the kernel level in `7.3.0-omarchy-rp6+ #6` via [0008-drm-msm-avoid-fault-coredump-deadlock-during-recovery.patch](../patches/kernel/0008-drm-msm-avoid-fault-coredump-deadlock-during-recovery.patch) and [0009-drm-msm-free-crash-state-asynchronously.patch](../patches/kernel/0009-drm-msm-free-crash-state-asynchronously.patch) (live-booted and verified).
