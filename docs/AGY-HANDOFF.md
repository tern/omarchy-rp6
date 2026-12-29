# AGY Handoff Guide | Porting Omarchy to Retroid Pocket 6

**English** | [繁體中文](AGY-HANDOFF.zh-TW.md) | [简体中文](AGY-HANDOFF.zh-CN.md)

**2026-12-24 · Phases 1, 2, and 3 (3A + 3B) all passed hardware verification.** The RP6 now non-destructively boots `7.3.0-omarchy-rp6+ #5` from microSD via the stock UEFI (`VOL−`), going straight into full native **Omarchy 4.6.3** (`graphical.target` → `greetd` → `uwsm` → `Hyprland 0.57.2` → `Quickshell`). The 120Hz upright landscape display, stereo speakers/PipeWire audio, Bluetooth 5.4, WCN7850 Wi-Fi 7, GPU acceleration, touch, gamepad, power profiles, and battery reporting all come up automatically, with **0** failed system or user units.

## Where to Pick Up

- Development host: x86_64 Omarchy host, working directory at the repository root. Target device: RP6 (QCS8550/SM8550, aarch64). The [live probe dump](rp6-live-probe.txt) comes from the original Armada OS install and is kept for reference only.
- Read [AGENTS.md](../AGENTS.md) first, then run `git status -sb` and `git diff`. Every boot-related change must preserve the stock UEFI and microSD dual-boot workflow—never write to internal storage, `abl_a`, or `abl_b`.
- Full roadmap: [omarchy-rp6-porting-plan.md](omarchy-rp6-porting-plan.md).

## 2026-12-24 Hardware Verification Results (`7.3.0-omarchy-rp6+ #5`)

| Item | Hardware Status |
|---|---|
| Kernel Version | `7.3.0-omarchy-rp6+ #5` |
| Root Filesystem (`/`) | `/dev/mmcblk0p2` (`ext4`, `rw,noatime`, `OMARCHY_ROOT`) |
| Boot Partition (`/boot`) | `/dev/mmcblk0p1` (`vfat`, `OMARCHY_ESP`) |
| Display Output | Visionox VTDR6130 1080×1920 120Hz DSC AMOLED in upright landscape (`fbcon=rotate:3`, `TER16x32`), cold and warm reboots go straight to `omarchy-rp6 login:`, `actual_brightness=4095`, no banding or artifacts |
| GPU / Firmware | Adreno A740 + GMU v4.1.9 loaded |
| Account & Services | `<user>` (`uid=1000`, `wheel`), `sudo`, `getty@tty1` running, `systemctl --failed` is **0** |
| Connectivity & Input | USB-C ECM `usb0` (`172.16.42.1/24`) passwordless SSH working, `wlp1s0` Wi-Fi 7 ready, gamepad `js0` and `event0..4` detected |

## 2026-12-24 Phase 2 Hardware Verification Results

| Item | Hardware Status |
|---|---|
| Compositor | `Hyprland 0.57.2-27` (Lua config) + `aquamarine 0.16.0` (`backend: drm`, `hardwareCursorsInUse: true`, 0 kernel errors after launch) |
| Orientation & Refresh Rate | `DSI-1` `1080x1920@120.00Hz`, `scale=1.5`, `transform=1` (upright landscape, logical `1280×720`) |
| GPU Acceleration | `freedreno FD740` OpenGL 4.6 Core / OpenGL ES 3.2, `Turnip Adreno (TM) 740` Vulkan 1.4.363 (Mesa 26.3.2) |
| Touchscreen | `generic ft5x06 (8d)` (FT5452), `input.touchdevice.transform = 1`, accurate four-quadrant touch switching |
| Gamepad | `RetroidPocket Gamepad` (`rsinput`, `0x2020:0x3001`, `ABS_X/Y/RX/RY -1024..1024`, `ABS_Z/RZ 0..1491`, `event1` / `js0`) |
| Network & Time | `wlp1s0` (WCN7850 Wi-Fi 7) connected to 5 GHz AP (10.5 MiB/s), `systemd-timesyncd` synced, Omarchy edge aarch64 + `omarchy-keyring` enabled |

## 2026-12-24 Phase 3 (3A + 3B) Hardware Verification Results

| Item | Hardware Status |
|---|---|
| Desktop & Boot Flow | Upgraded to `omarchy-4.6.3-1` (`omarchy-settings-4.6.3-1`, `hyprland 0.57.2-28`, `systemd 263-1`, `uwsm 0.28.0-1`, `linux-firmware-qcom 20261124-1`, `gamescope 3.17.4-1` via `omarchy-update -y` on 2026-12-26) + `Quickshell` + `uwsm` + `greetd` (`graphical.target` autologin on `tty1`), verified across reboot with `/boot/EFI/BOOT/grub.cfg` SHA-256 unchanged, all 11 RP6 firmware files intact, **0** failed system/user units, **0** pending migrations, no polkit prompts |
| Audio | `snd-soc-aw88166` (`/etc/modules-load.d/rp6-audio.conf`) auto-binds I2C `1-0034` / `1-0035`; `SM8550-RetroidPocket-I2S` + PipeWire / WirePlumber + RTKit ready automatically at boot (stereo speakers verified by ear with 440 Hz tone; headset and built-in mic registered) |
| Bluetooth 5.4 | `rp6-bt-bdaddr.service` (with 25s mgmt index retry) sets `hci0` at boot to a persistent locally administered address `02:52:50:XX:YY:ZZ` (hashed from `/sys/devices/soc0/serial_number`), `Powered: yes`, `bt-agent.service` active |
| Power, Thermals & Input | `upower` (`qcom-battmgr-bat` 6000mAh, 42% / 3.79V / 33°C), `omarchy-power-profiles-daemon` (`performance` / `balanced`), `pwmfan` (`hwmon47` / `cooling_device4`), `brightnessctl` (`ae94000.dsi.0` + `htr3212` RGB), hardware volume/brightness keys |
| Boot & Package Protection | `/etc/pacman.d/hooks/90-omarchy-boot-splash.hook` and `91-omarchy-initcpio-rebuild.hook` masked to `/dev/null`, `/etc/mkinitcpio.conf.d/zz-rp6-hooks.conf` pins `HOOKS` and `COMPRESSION="zstd"`, `/etc/polkit-1/rules.d/50-rp6-networkmanager.rules` (keeping `0750 root:polkitd`), `/boot/EFI/BOOT/grub.cfg` SHA-256 unchanged throughout |
| Added Runtime Packages | `qt6-imageformats` (`.webp` wallpaper), `bluez-tools` (`bt-agent`), `omarchy-power-profiles-daemon`, `python-gobject` (`screensaver.py`) |

## Persisted Kernel Patches & Image Details

All 7 verified kernel patches are exported under `patches/kernel/` and applied idempotently by [02-build-kernel.sh](../scripts/02-build-kernel.sh) during builds (`git apply --reverse --check`):

1. `0001-iommu-arm-smmu-qcom-add-sm8550-mdss-identity-domain.patch` — Add `qcom,sm8550-mdss` to `qcom_smmu_client_of_match` to avoid the `15000000.iommu` `SID=0x1c00` context fault.
2. `0002-clk-qcom-dispcc-sm8550-enable-parent-for-mdp-rcg.patch` — Armada/ROCKNIX `0002`: enable `CLK_OPS_PARENT_ENABLE` on `disp_cc_mdss_mdp_clk_src`.
3. `0003-drm-msm-dpu-reset-dsc-cmn-main-cnf-on-disable.patch` — Armada/ROCKNIX `0010` hunk 7: clear `DSC_CMN_MAIN_CNF` when disabling DSC 1.2.
4. `0004-drm-msm-dsi-reparent-byte-pixel-src-to-xo-on-disable.patch` — Armada/ROCKNIX `0048`: reparent byte/pixel clock sources back to XO on DSI disable.
5. `0005-drm-msm-dsi-phy-7nm-init-pll-system-muxes-on-enable.patch` — **Critical fix (Armada `0048b`, fixes Linux 7.3 regression `cb55f39bf7b1`)**: write `REG_DSI_7nm_PHY_PLL_SYSTEM_MUXES = 0xc0` and call `ndelay(250)` when `dsi_7nm_phy_enable()` sets `pll->pll_enable_cnt = 1`.
6. `0006-drm-panel-vtdr6130-align-rp6-init-with-armada.patch` — Align RP6 Visionox VTDR6130 init sequence, delays, and `MIPI_DSI_MODE_LPM` with Armada.
7. `0007-arm64-dts-qcom-rp6-add-back-paddle-keys.patch` — Register back paddles M1/M2 as `gpio-keys` (GPIO 57 `BTN_Z`, GPIO 58 `BTN_C`), matching Armada OS.

> Panel rails (`vdd_disp_1v8` / `vdd_disp_2v8`) in `qcs8550-retroidpocket-rp6.dts` remain without `regulator-boot-on`, letting `regulator-fixed` fully power-cycle reset the panel before `msm_dpu` first enables it. Cold boots light up directly with no manual DPMS off→on toggle required. Patch `0007` only adds the back-paddle `gpio-keys` nodes.

Additionally, [kernel-rp6.fragment](../configs/kernel-rp6.fragment) builds `CONFIG_DRM_MSM`, `CONFIG_DRM_PANEL_VISIONOX_VTDR6130`, and the full dependency chain including `CONFIG_QRTR` / `CONFIG_QCOM_PD_MAPPER` into the kernel (`=y`) so `msm_dpu` binds early at `t=0.717s`, while keeping `CONFIG_IOMMU_DEFAULT_DMA_STRICT=y`.

| Item | Current Baseline |
|---|---|
| Image | `build/omarchy-rp6-phase1.img`, 16 GiB, mode 600 |
| SHA-256 (synced & cleaned) | `dcc540e6f19ea2688623f62685554d6a75a2b6bcca57281ea7c3105a0699b86c` |
| Boot Layout | GPT, 512 MiB FAT32 `OMARCHY_ESP`, ext4 `OMARCHY_ROOT`, ARM64 GRUB |
| Default GRUB Args | Main entry: `fbcon=rotate:3 fbcon=font:TER16x32`, `console=ttyMSM0,115200n8`, `quiet splash loglevel=3 plymouth.ignore-serial-consoles systemd.show_status=0 rd.systemd.show_status=0 vt.global_cursor_default=0`. The panel is not a console, so boot text stays off and Plymouth shows the Omarchy logo (verified 2026-12-25). Full logs remain in `dmesg` / `journalctl -k`. Safe Debug keeps `console=tty0`, `earlycon=efifb`, and `loglevel=7`. |

## Common Scripts

- [09-usb-ssh-rp6.sh](../scripts/09-usb-ssh-rp6.sh): Creates a persistent NetworkManager `rp6-usb-debug` profile (`172.16.42.2/24` ↔ RP6 `172.16.42.1/24`) and opens SSH.
- [11-finalize-rp6-phase1.sh](../scripts/11-finalize-rp6-phase1.sh): Cleans temporary diagnostic services and the `rp6debug` hook on the RP6 over USB-C SSH, updates GRUB / `/boot/dtbs/qcom/qcs8550-retroidpocket-rp6.dtb` (skipping initramfs rebuild if `mkinitcpio.conf` is unchanged), and reboots.
- [06-sync-sd-boot.sh](../scripts/06-sync-sd-boot.sh) / [07-rebuild-and-sync-sd.sh](../scripts/07-rebuild-and-sync-sd.sh): Helpers for offline microSD syncing.
- [hyprland-rp6.lua](../configs/hyprland-rp6.lua): Hyprland 0.57+ Lua config (note that Wayland `transform` rotates counter-clockwise, so upright landscape is `transform = 1`, unlike `fbcon=rotate:3`).
- [12-phase2-bootstrap.sh](../scripts/12-phase2-bootstrap.sh): Syncs time, applies the quiet Plymouth splash GRUB config, connects Wi-Fi 7, configures the Omarchy edge repo, and installs Hyprland plus test tools.
- [13-phase2-launch-hyprland.sh](../scripts/13-phase2-launch-hyprland.sh): Starts/stops Hyprland on `tty1` via `systemd-run` (`PAMName=login`) and captures `grim` screenshots.
- [14-phase2-test-input.sh](../scripts/14-phase2-test-input.sh): Verifies raw gamepad (`RetroidPocket Gamepad`) or touch (FT5452) events with `evtest`.
- [15-phase3-audio-bt.sh](../scripts/15-phase3-audio-bt.sh): Loads/persists `snd-soc-aw88166`, installs PipeWire / WirePlumber / BlueZ / `brightnessctl`, and verifies audio hardware.
- [16-phase3-bt-polish.sh](../scripts/16-phase3-bt-polish.sh): Installs `rtkit` / `upower`, deploys `rp6-bt-bdaddr.service`, and binds hardware volume/brightness keys.
- [17-phase3-omarchy-desktop.sh](../scripts/17-phase3-omarchy-desktop.sh): Masks Omarchy boot hooks, installs `zz-rp6-hooks.conf` and polkit rules, installs full native `omarchy` plus runtime packages, initializes the migration baseline, configures `greetd` + `graphical.target`, and verifies the desktop comes up.
- [18-phase3-omarchy-polish.sh](../scripts/18-phase3-omarchy-polish.sh): Completes and verifies Phase 3B protection rules, runtime packages, migration baseline, `graphical.target`, and `rp6-bt-bdaddr.sh` retry logic on the device (supports automatic USB-C/Wi-Fi detection and `--reboot`).
- [19-phase4-expand-rootfs.sh](../scripts/19-phase4-expand-rootfs.sh): Safely expands microSD `OMARCHY_ROOT` (`/dev/mmcblk0p2`) and `ext4`/`btrfs` online to full capacity (strictly excludes internal UFS `/dev/sd*`, supports `--dry-run` and `--host`).
- [20-phase4-handheld-ux.sh](../scripts/20-phase4-handheld-ux.sh): Deploys Phase 4B handheld UX (`squeekboard`, `inputplumber`, `gtk-layer-shell`, `fcitx5-rime`, `rime-bopomofo`, `wayvnc`, `rp6-osk-toggle` / `rp6-osk-layout` / `rp6-ime-toggle` / `rp6-ime-candidates` / `rp6-keyboard-theme` / `rp6-input-mode` / `rp6-fan-status` / `rp6-screen-off` / `rp6-backlight` / `rp6-mirror`, `rp6-backlight.service`, `rp6-ime-candidates.service`, `rp6-mirror-firewall.service`, `90-rp6-backlight.rules`, `60-rp6-io-scheduler.rules` with pacman `NoExtract`, `90-rp6-iio.rules`, Hyprland bindings/looknfeel, `10-rp6-s2idle.conf`, and `rp6-s2idle-cpuidle`).
- [21-phase4-steam-fex.sh](../scripts/21-phase4-steam-fex.sh): Installs and verifies native 4 KiB ARM64 Steam + FEX-Emu (and optional RetroArch / PPSSPP with `--with-emulators`).
- [22-phase4-verify-peripherals.sh](../scripts/22-phase4-verify-peripherals.sh): Inspects and tests USB-C DP Alt Mode, PipeWire sinks/sources (`--audio-test`, `--mic-test`), and `s2idle` (`--diagnose-s2idle`, `--test-s2idle`).
- [23-mirror-rp6.sh](../scripts/23-mirror-rp6.sh): Launches opt-in `wayvnc` screen mirroring from RP6 over USB-C or Tailscale (Wi-Fi LAN TCP/5900 blocked by nftables).
- [24-phase4-voice-io.sh](../scripts/24-phase4-voice-io.sh): Deploys Chinese voice I/O (`voxtype-bin 1.4.0` CPU `SenseVoiceSmall-Q8_0.gguf` + `opencc s2twp`, dual-track `rp6-tts` with `edge-tts >= 7.4.3` and offline `sherpa-onnx v2.0.4` `matcha-icefall-zh-baker`, 48 kHz PipeWire RNNoise source, and `Start` → `XF86Launch5` push-to-talk binding).
- Phase 3B / 4 configs: `configs/omarchy-hypr/{monitors,input,looknfeel,autostart,bindings}.lua`, `configs/polkit/{50-rp6-networkmanager,50-rp6-suspend}.rules`, `overlay/etc/greetd/config.toml`, `overlay/etc/mkinitcpio.conf.d/zz-rp6-hooks.conf`, `overlay/etc/nftables.d/rp6-mirror-only.nft`, `overlay/etc/pipewire/pipewire.conf.d/90-rp6-rnnoise.conf`, `overlay/etc/systemd/system/rp6-mirror-firewall.service`, `overlay/etc/systemd/user/{rp6-backlight,rp6-ime-candidates}.service`, `overlay/etc/udev/rules.d/{60-rp6-io-scheduler,90-rp6-backlight,90-rp6-iio}.rules`, `overlay/usr/local/bin/{rp6-screen-off,rp6-backlight,rp6-ime-toggle,rp6-ime-candidates,rp6-keyboard-theme,rp6-osk-layout,rp6-mirror,rp6-tts,rp6-voice-input,rp6-voice-postprocess}`, `overlay/usr/local/share/rp6/{hooks/50-rp6-keyboard,rime/,squeekboard/keyboards/,voxtype/config.toml.template}`, `overlay/usr/local/share/{applications/rp6-screen-off.desktop,applications/rp6-tts.desktop,icons/rp6-screen-off.svg}`, `overlay/usr/local/sbin/rp6-bt-bdaddr.sh`, `overlay/usr/lib/systemd/system-sleep/rp6-s2idle-cpuidle`.

## Phase 4 Next Steps

1. ~~Expand the `OMARCHY_ROOT` partition and filesystem to the full 1 TB microSD capacity (currently at the 16 GiB image size).~~ **Completed (2026-12-24)**: Expanded online to `953.1 GiB` via `19-phase4-expand-rootfs.sh` (`df -h /`: `938G` total, `895G` available); `sfdisk --verify` reported no errors and `/boot/EFI/BOOT/grub.cfg` remained unchanged.
2. Handheld UX polish:
   - **Suspend/resume (`s2idle`) — Verified (2026-12-24)**: Identified that `cpuidle/state1` (`cpu-sleep-*-0` PSCI/RPMh power collapse) causes `s2idle` lockups/reboots on SM8550; added [rp6-s2idle-cpuidle](../overlay/usr/lib/systemd/system-sleep/rp6-s2idle-cpuidle) to temporarily disable `state1` during `pre`/`post` suspend and [50-rp6-suspend.rules](../configs/polkit/50-rp6-suspend.rules) for passwordless `wheel` suspend over SSH. Both `ssh 172.16.42.1 'systemctl suspend'` and power-button wake are verified on hardware (`state1/disable` restored to `0` on resume).
   - **Desktop controls — Verified (2026-12-28)**: Sticks, face buttons, and both directions of the right-stick desktop/gamepad toggle are verified. Updated `rp6-desktop.yaml` maps `M2` (`RightPaddle1`) to `Super+W` (close focused window), `X` (`West`) to `Backspace`, and `Start` to `KeyF14` (XKB `XF86Launch5` push-to-talk dictation). Hyprland autostart runs `rp6-input-mode desktop`, keeping **RP6 Desktop** active on boot.
   - **Back paddles — M1/M2 mapped in Desktop mode**: `patches/kernel/0007-arm64-dts-qcom-rp6-add-back-paddle-keys.patch` exposes M1/M2 as gpio-keys (GPIO 57 `BTN_Z`, GPIO 58 `BTN_C`). The running DTB has those nodes. Desktop mode maps M1 to `Super+Ctrl+T` and M2 (`RightPaddle1`) to `Super+W` (close window; verified live 2026-12-28); `SUPER+ALT+W` remains available from keyboard to cycle workspaces 1–5. Gamepad mode preserves M2 as `RightPaddle1`.
   - **Dock Screen Off (`rp6-screen-off`) — Deployed & DPMS-verified (2026-12-26, `37099bc`)**: Pinned to the Omarchy Dock; disables the touchscreen at runtime, inhibits ScreenSaver idle/lock, turns `DSI-1` off via `hl.dsp.dpms` with `set_dpms_with_retry()` (5×150 ms), and wakes on button press or joystick movement (desktop and gamepad modes). Automated DPMS off→on round-trip verified; in-hand physical button/stick feel still to confirm.
   - **Boot speed optimizations — Verified (2026-12-26, `ad0d127`)**: GRUB `timeout=1` (live `/boot/EFI/BOOT/grub.cfg` SHA-256 `248d217e8d54cf2fdb6b4d2b22fd10cbdd9bca2c5a11b6dcca680220b1fe2478`), `zstd` initramfs (`zz-rp6-hooks.conf`), `/boot` `x-systemd.automount`, and `rp6-usb-gadget.service` decoupled from `Before=network.target sshd.service`. Reboot verified `graphical.target` dropped `10.4s → 8.4s` (total boot `~22.1s → ~19.2s`).
   - **On-screen keyboard & touch candidate bar — Verified in Firefox (2026-12-26, `37099bc`, `7c98c13`, `795eb94`)**:
     - `rp6-keyboard-theme` + `50-rp6-keyboard` hook styles Squeekboard from Omarchy's active `colors.toml` and monospace font.
     - 12 layouts (Split thumb default `470 + 320 gap + 470` across `1280×270` + instant Centered toggle via `rp6-osk-layout` `F8`, covering EN, Daqian Zhuyin, and Array 30 in root + `terminal/` variants). Action row uses device-scoped `F8`–`F12` (`keymap_idx = 0`) and Zhuyin/Array keys emit via `text:` so Hyprland + `fcitx5` never cache a mismatched XKB keymap.
     - `rp6-ime-candidates` (`gtk-layer-shell` Kimpanel `org.kde.impanel`, `rp6-ime-candidates.service`) docks a touch-friendly candidate bar directly above Squeekboard (`y=400, h=50`, `KeyboardMode.NONE`), supporting direct tap selection and `◀`/`▶` paging without stealing focus.
     - `fcitx5-rime` + `rime-bopomofo` (`bopomofo_tw`) replaces `chewing` in the default 3-way cycle (`keyboard-us` → `rime` → `array`) so Zhuyin shows live auto-candidates and 1-tap selection while supporting continuous phrase typing. Verified live in Firefox (`你好`, `妳`, `ㄅㄚˉ`, Array 30 `渭`).
     - Known limitation: uppercase English via Squeekboard's `Shift` layer (`keymap_idx = 1`) still emits lowercase under Hyprland's `CInputMethodKeyboardGrabV2` keymap cache while `fcitx5` is active.
   - **Opt-in screen mirroring (`rp6-mirror`) — Verified (2026-12-26, `37099bc`)**: `wayvnc --max-fps=30` bound strictly to USB-C (`172.16.42.1`) or `tailscale0`, with `rp6-mirror-only.nft` + `rp6-mirror-firewall.service` dropping TCP/5900 on Wi-Fi LAN; paired with host helper `scripts/23-mirror-rp6.sh`.
   - **Backlight persistence (`rp6-backlight.service`) — Verified (2026-12-26)**: Masked early-boot `systemd-backlight@backlight:ae94000.dsi.0.service` (which failed with `EINVAL` before panel power-on); added the `rp6-backlight` user service bound to `graphical-session.target` plus `90-rp6-backlight.rules` (`video` group write access). Save/restore round-trip verified and `systemctl --failed` is **0**; cross-reboot brightness restore still to confirm.
   - **Boot log cleanup — Verified (2026-12-26)**: Replaced `60-omarchy-io-scheduler.rules` with `60-rp6-io-scheduler.rules` + pacman `NoExtract` to skip internal UFS (`*ufshc*`) shared-tagset `EBUSY` errors while keeping `kyber` on `mmcblk0`; added `90-rp6-iio.rules` (`ID_INPUT=0` on `spmi-adc5-gen3` PMIC ADC) to stop InputPlumber's 30-recheck timeout warning.
   - **Power-saving boot args evaluation (2026-12-26)**: Keep `clk_ignore_unused pd_ignore_unused regulator_ignore_unused` in `configs/grub-rp6.cfg` for now (`gcc-sm8550` / `gpu_cc-sm8550` hold `sync_state()` pending on `3d6a000.gmu`, and `1c00000.pcie`, `wcn7850-pmu`, `3d00000.gpu` rely on dummy regulators).
   - **Fan curves, zram & journald — Verified (2026-12-26)**:
     - Added [rp6-fand](../overlay/usr/local/sbin/rp6-fand), [rp6-fan-mode](../overlay/usr/local/bin/rp6-fan-mode), and [rp6-fand.service](../overlay/etc/systemd/system/rp6-fand.service) with 4 modes (`quiet` / `balanced` default / `performance` / `auto`), 3°C hysteresis across bound `cpuss0..3`, `gpuss-0/1/2/7`, and `cpu7-top` sensors, ≥85°C forced high cooling, and safe release (matching the DTS step curve on normal `auto` return, or PWM 220 on abnormal exit / ≥70°C). Verified live (`performance`: `pwm1=50` / `1627 RPM`; `auto` at 42.6°C: `pwm1=0` / `117 RPM` spooling down; `balanced` at 42.2°C: `0 RPM`, 45.7°C: `pwm1=75` / `498 RPM`).
     - Installed `zram-generator 1.2.1-1` (using `omarchy-settings`'s `90-omarchy.conf`: `5.6G` `lzo-rle`, `priority=100`, `discard=pages`) plus [99-rp6-zram.conf](../overlay/etc/sysctl.d/99-rp6-zram.conf) (`vm.swappiness=180`, `vm.page-cluster=0`).
     - Deployed [50-rp6-size.conf](../overlay/etc/systemd/journald.conf.d/50-rp6-size.conf) (`SystemMaxUse=64M`, `RuntimeMaxUse=32M`, `MaxRetentionSec=14day`); journal usage trimmed `102M → 61.3M`.
   - **Big-icon handheld launcher & gaming mode — Verified (2026-12-26)**:
     - Added Omarchy native plugin `rp6.launcher` (`overlay/usr/local/share/rp6/plugins/rp6.launcher/`, installed as regular files into `~/.config/omarchy/plugins/rp6.launcher/`), bound to `SUPER + SHIFT + L`, placed on the top bar left of workspaces, and pinned to the dock (`rp6-launcher.desktop`). Passes `omarchy-plugin-validate` and `omarchy-agent-look-plugin` with 0 errors; verified live with `grim` (`docs/images/rp6-launcher.png`).
     - Added [rp6-gaming-mode](../overlay/usr/local/bin/rp6-gaming-mode) (`steam` Big Picture / `retroarch` / `ppsspp` fullscreen with hidden OSK, `gamepad` input, `performance` fan curve, and automatic restore on exit), [rp6-launcher-toggle](../overlay/usr/local/bin/rp6-launcher-toggle), and [rp6-ui-scale](../overlay/usr/local/bin/rp6-ui-scale) (`1.5×` ↔ `2.0×` live verified on `DSI-1`; Agent captures: `docs/images/rp6-agent-scale-15x.png`, `docs/images/rp6-agent-scale-2x.png`).
   - **Chinese voice I/O (`24-phase4-voice-io.sh`) — Verified live (2026-12-28)**:
     - Research report saved at [rp6-zh-voice-io-report.html](rp6-zh-voice-io-report.html); live recording OSD capture saved at `docs/images/rp6-voice-dictation.png`.
     - Deployed `voxtype-bin 1.4.0-1` (CPU `neon-i8mm`, no Vulkan; `engine = "gguf"`, `model = "SenseVoiceSmall-Q8_0.gguf"`, `architecture = "sensevoice"`), `rp6-voice-postprocess` (tag strip + single `opencc -c s2twp.json`), `rp6-voice-input` (stops active TTS + hides Squeekboard on start), `rp6-tts` (online `edge-tts 7.4.3` `zh-TW-HsiaoChenNeural` / `YunJheNeural` fallback + offline `sherpa-onnx v2.0.4` `matcha-icefall-zh-baker` + `vocos-22khz-univ.onnx`), and optional 48 kHz PipeWire `rp6_rnnoise_source` (`90-rp6-rnnoise.conf`).
     - Key fix: InputPlumber `KeyF14` (evdev `184` / `<FK14>` `192`) maps to **`XF86Launch5`** in default XKB `us` keymap, so `configs/omarchy-hypr/bindings.lua` binds `o.bind_hold("XF86Launch5", ...)` for top-right `Start` push-to-talk (plus `SUPER+SHIFT+V` toggle and `SUPER+SHIFT+R` TTS).
     - Verified live: `SenseVoiceSmall-Q8_0.gguf` loaded in `0.19s` and transcribed `6.86s` audio in `0.24s` (`RTF=0.073`, total CLI `0.50s`); `edge-tts 7.4.3` synthesized `6.86s` MP3 in `2.88s` (`41,184 B`); offline Matcha synthesized `2.78s` WAV in `1.31s` (`RTF=0.472`, `122,518 B`); `rp6-voice-postprocess` turned `<|zh|><|NEUTRAL|><|Speech|>软件和算法测试` into `軟體和演算法測試`. `Start`, `M2`, and `X` bindings confirmed in-hand; system/user failed units `0/0`; GRUB SHA-256 unchanged (`248d217e...`).
   - **Still open**: optionally fix uppercase English `Shift` on Squeekboard while `fcitx5` is active, and confirm in-hand `rp6-screen-off` physical button/stick wake feel plus cross-reboot `rp6-backlight.service` brightness restore.
3. External expansion and gaming — **FEX Turnip Vulkan, emulators & Steam game launch verified; wired peripherals pending** (2026-12-29):
   - Installed: `steam 1.0.0.87-4`, `fex-emu` / `fex-emu-steam 2611.1.r20261207.f6abfc287b-2`, `retroarch 1.22.2-6`, and `ppsspp 1.20.4-4`.
   - **FEX Turnip Vulkan fixed (2026-12-26)**: Omarchy's Aurora `fex-emu` build compiles with `-DBUILD_THUNKS=OFF` (no host/guest thunk `.so` files), so `21-phase4-steam-fex.sh` now layers Arch x86_64/i686 `vulkan-freedreno` + `mesa` + `libdisplay-info` + implicit layers over `fex-emu-rootfs-arch` via [rp6-fex-mesa-setup](../overlay/usr/local/sbin/rp6-fex-mesa-setup), [rp6-fex-mesa.service](../overlay/etc/systemd/system/rp6-fex-mesa.service), and [60-rp6-fex.conf](../overlay/etc/environment.d/60-rp6-fex.conf). Verified live: `FEXBash -c 'vulkaninfo --summary'` exposes `Turnip Adreno (TM) 740` (`turnip Mesa driver`, `Mesa 26.3.1-arch1.3`, API `1.4.363`), with both x86-64 and i386 `libvulkan_freedreno.so` present.
   - **Built-in mic verified (2026-12-26)**: `22-phase4-verify-peripherals.sh --host rp6 --mic-test` captured `MIC_TEST: frames=117760 peak=19143/32767`.
   - **Steam + Proton Experimental (ARM64) game launch verified (2026-12-29)**: *Qunxia Survivor* (`群侠传：幸存者`, AppID `4957110`, Godot 4.6.1 `gl_compatibility` OpenGL x86_64) launched live via both `steam -silent` and Steam Big Picture (`SteamLinuxRuntime_4-arm64` + `Proton Experimental (ARM64)` + Freedreno FD740 OpenGL 4.6). `steamclient64.dll`, `gameoverlayrenderer64.dll`, `libqx_native`, cloud saves, and PipeWire 48 kHz audio all worked cleanly; after first-run 138-shader warmup (~20–35 s, preceded by ~10–15 s solid grey screen), subsequent Big Picture launches reach opening CG in ~7 s at 60 FPS (`low1_ms: 16.8`). Enabled `en_US.UTF-8` locale (`04-build-sd-image.sh`, `21-phase4-steam-fex.sh`, and live RP6) to eliminate `pv-locale-gen` delay (`SteamLinuxRuntime_4-arm64/_v2-entry-point -- /usr/bin/true` verified `0.695s`, 0 warnings), and updated `configs/omarchy-hypr/looknfeel.lua` to match `^Steam Big Picture (Mode|模式)$` (note: live RP6 `~/.config/hypr/looknfeel.lua` also carries `cursor.no_hardware_cursors = true`, which `21-phase4-steam-fex.sh` would overwrite if re-run).
   - **Still requires physical cable/hands-on**: USB-C DP Alt Mode video, DP0 audio, and 3.5mm headset jack detection/playback.
