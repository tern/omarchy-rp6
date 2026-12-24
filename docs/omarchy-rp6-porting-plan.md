# Omarchy × Retroid Pocket 6 (QCS8550) Native Porting Plan

**English** | [繁體中文](omarchy-rp6-porting-plan.zh-TW.md) | [简体中文](omarchy-rp6-porting-plan.zh-CN.md)

*Technical Blueprint · Native Arch Linux / Hyprland Handheld Port*

Built on `RetroidPocket/linux` (`retroidpocket/v7.3`) and the official Omarchy aarch64 (`edge`) repositories, this plan prioritizes a **non-destructive stock UEFI (`VOL−`) + microSD dual-boot** route to deliver a true native Omarchy handheld OS without proot or chroot.

| Field | Value |
|---|---|
| Device | Retroid Pocket 6 (RP6) |
| Target SoC | QCS8550 / SM8550 |
| GPU / Vulkan | Adreno 740 (Turnip) |
| Display Panel | VTDR6130 1080×1920@120 |
| Memory Page | 4KB Native (FEX-friendly) |
| Kernel | Linux 7.3 (Mainline) |
| Current OS (SD) | Armada OS (bootable) |
| Boot Mode | Stock UEFI + GRUB + DTB |
| Repo | `tern/omarchy-rp6` |
| Updated | 2026-12-21 |

## 0. Live Probe & Host Environment Status

> [!TIP]
> **Major Advantage: RP6 Already Boots Armada OS from microSD**
>
> This confirms that the RP6 boot chain (UEFI / OpenABL), microSD read/write, panel bring-up, and proprietary firmware bundle are already verified on real hardware. We can back up `/usr/lib/firmware/qcom/...`, `aw883xx_acf.bin`, boot arguments, and a baseline `dmesg` directly from the running Armada OS install—**no need to unpack Android OTAs or root the device**.

> [!TIP]
> **Live RP6 Probe Complete (Armada OS 20261109.dfed5d6 / Linux 7.2.6)**
>
> Read-only probing is complete via `./scripts/00-probe-rp6.sh` (full snapshot: [docs/rp6-live-probe.txt](rp6-live-probe.txt)), and all required firmware has been extracted and checksum-verified via `./scripts/01-extract-firmware.sh --from-ssh rp6` (`SHA256SUMS` passed; excluded from git).
>
> - **UEFI status:** confirmed `/sys/firmware/efi` exists (including `efivars` and `esrt`).
> - **microSD layout:** `mmcblk0` (953.6G) partitioned into `p1` 501M vfat (`ARMADA`, `/boot/efi`), `p2` 1G ext4 (`/boot`), `p3` 952.1G btrfs (`/`).
> - **Verified cmdline:** synced `allow_mismatched_32bit_el0 fw_devlink.strict=1 pcie_ports=compat psi=1 cpufreq.default_governor=schedutil swiotlb=8192` into `configs/grub-rp6.cfg`.
> - **Extracted firmware (`firmware-staging/`):** `adsp.mbn` (28M), `adsp_dtb.mbn` (16K), `aw883xx_acf.bin` (84K), `adspr.jsn` / `adsps.jsn` / `adspua.jsn` / `battmgr.jsn`, `cdsp.mbn` (6.8M, from `ayn/`), `cdsp_dtb.mbn` (8K, from `ayn/`), `a740_zap.mbn` (12K, decompressed from `.xz`).
> - **Extra loaded modules:** added `CONFIG_ATH12K_WIFI7=m`, `CONFIG_VIDEO_QCOM_IRIS=m`, `CONFIG_INPUT_QCOM_SPMI_HAPTICS=m` (`qcom_hv_haptics`, used by `rsinput` rumble) to `configs/kernel-rp6.fragment`.
> - **Display / power / suspend:** `card1-DSI-1` native `1080x1920` (dual mode), `card1-DP-1`, `renderD128`, `[s2idle] deep`; `inputplumber.service` running.

| Host Check Item | Status | Notes / Action Required |
|---|---|---|
| Host environment | OK | Omarchy x86_64 host (`7.3.8-1-omarchy`) · ≥30 GB free recommended |
| Cross Compiler / QEMU | Note | `aarch64-linux-gnu-gcc` (Arm GNU Toolchain 14.2.1); `qemu-aarch64` binfmt enabled |
| Image & audio build tools | OK | `cmake`, `alsatplg`, `m4`, `dtc`, `pahole`, `flex`, `bison`, `openssl`, `parted`, `mkfs.vfat`, `mkfs.ext4`, `mkfs.btrfs`, `bsdtar` |
| Missing packages | Pending | `sudo pacman -S --needed bc arch-install-scripts` (required for kernel build and `pacstrap`/`arch-chroot`) |
| GitHub CLI | OK | Optional; authenticated with `repo` scope for publishing |

## 1. Overall Architecture & Technical Strategy

### Open-Source Approach Comparison & Trade-offs

| Reference Project | Target Scenario | Core Stack | Gap vs. Our Goal | Decision |
|---|---|---|---|---|
| **ROCKNIX** (`SM8550`) | Retro emulation handheld (EmulationStation) | Read-only Buildroot SquashFS + OpenABL | Not Arch Linux, not a full desktop distro | **Reference**: hardware bring-up and OpenABL; **Exclude**: read-only SquashFS base |
| **Armada OS** (`armada-os/armada`) | SteamOS-like ARM handheld (Steam + FEX + KDE) | Fedora `bootc` + ROCKNIX kernel/OpenABL + `dtbloader` + `inputplumber` | Immutable Fedora, not Arch / Hyprland | **Strong reference**: `dtbloader`, `inputplumber`, FEX/Turnip, live RP6 firmware source |
| **Omarchy aarch64** (`omacom/omarchy*`) | Snapdragon X laptop native Arch + Hyprland | Omarchy ALARM mirror + `[omarchy]` repo + `linux-omarchy-aarch64` (`7.3.8`) | Laptop defaults (Windows firmware extraction, multi-device UKI/Limine) | **Adopt directly**: userspace, repos, and Kconfig baseline |
| **Omarchy Pocket** (`pocket-nexus/omarchy-pocket`) | Lightweight handheld shell (`proot` / PocketJS) | Container on top of Android + PocketJS shell | Not native Linux, not real Hyprland | **Exclude**: container architecture (layout ideas for small screens only) |

```mermaid
flowchart LR
    UEFI["STOCK / OPENABL — RP6 UEFI (VOL-): zero changes to internal abl partitions"]
    GRUB["ESP FAT32 (p1, 512M) — GRUB AA64 + DTB: explicitly loads rp6.dtb"]
    KERNEL["KERNEL + INITRAMFS — linux-omarchy-rp6 7.3: VTDR6130, RSInput, MSM"]
    ROOTFS["ROOTFS (p2, ext4 / Btrfs) — Omarchy aarch64 + Hyprland: Turnip, AudioReach, InputPlumber"]
    FW["FW LAYER (/usr/lib/firmware/qcom/sm8550/retroidpocket/): adsp.mbn, adsp_dtb.mbn, cdsp.mbn, cdsp_dtb.mbn, a740_zap.mbn, aw883xx_acf.bin, SM8550-RetroidPocket-I2S-tplg.bin"]

    UEFI --> GRUB --> KERNEL --> ROOTFS
    FW -.-> KERNEL
    FW -.-> ROOTFS
```

### 1.1 Recommended Base: Clean `pacstrap` + Omarchy aarch64 Mirror + Local `[platform]` Repo

- **Do not unpack/rework `omarchy-snapdragon.iso`**: the ISO installer is coupled to laptop disk encryption, Limine/systemd-boot, and Windows firmware extraction, making it expensive to adapt and hard to track upstream.
- **Adopt clean `pacstrap` + `configs/pacman-rp6-edge.conf`**: aligned directly with `omacom/omarchy-iso`'s official `configs/pacman-online-aarch64-edge.conf`:
  - `[platform]` (highest priority; hosts `linux-omarchy-rp6`, `rp6-audio-config`, `rp6-firmware`)
  - `[omarchy]` → `https://pkgs.omarchy.org/edge/$arch`
  - `[core]` / `[extra]` / `[alarm]` / `[aur]` → `https://arm-mirror.omarchy.org/$arch/$repo`
- Always use Omarchy's synchronized official mirror to avoid `hyprland` / `aquamarine` ABI mismatches with upstream Arch Linux ARM.

### 1.2 Kernel Strategy: Two-Stage Plan (Both on Linux 7.3)

Verification confirmed that **`omacom/omarchy-pkgs`'s `linux-omarchy-aarch64` (`7.3.8`) and `RetroidPocket/linux` (`retroidpocket/v7.3`, base `c03c1a14`) are both on the Linux 7.3 series**, and RP6-specific changes are tightly scoped (~12 commits).

1. **Phases 1–3 (Bring-up)**: compile `RetroidPocket/linux` (`retroidpocket/v7.3`) directly using `linux-omarchy-aarch64`'s `config.aarch64` as the base, layered with `configs/kernel-rp6.fragment` (do not use bare mainline `defconfig`, which lacks Btrfs, zram, cgroup v2, nftables, and overlayfs). Package as `linux-omarchy-rp6` with `provides=('linux-omarchy')`.
2. **Phase 4+ (Long-term maintenance)**: rebase the ~12 key RP6 commits (DTS, `rsinput`, `panel-visionox-vtdr6130`, `leds-htr3212`, 2 DPU command-mode patches, 3 audio/SoundWire patches) as a patch series onto `linux-omarchy-aarch64`, gaining Omarchy's **BORE CPU scheduler, ADIOS I/O scheduler**, and `ath12k`/`drm/msm` fixes.

### 1.3 Boot Method Comparison

| Option | How It Works | Pros | Cons / Risks | Recommended Role |
|---|---|---|---|---|
| **A. Stock UEFI (`VOL−`) + GRUB** | SD FAT32 ESP holds `EFI/BOOT/BOOTAA64.EFI`; `grub.cfg` explicitly invokes `devicetree` | **Never touches internal `abl_a`/`abl_b`**; ejecting the card returns to Android with no brick risk | Holding `VOL−` is required to select UEFI for Linux | **Preferred for Phases 1–3** |
| **B. OpenABL / ROCKNIX ABL + `dtbloader`** | Flash custom OpenABL to `abl_a`/`abl_b` (used by some Armada installs) | Can default to Linux and support UEFI variables (requires QSEECOM patch) | **No public QFIL/EDL unbrick package** for RP6; high brick risk | **Optional for Phase 4** (or reuse if already installed) |
| **C. `fastboot boot`** | Send temporary `boot.img` (`Image.gz` + appended DTB) over USB | Fast kernel iteration without swapping the microSD card | Single boot only; requires unlocked bootloader | **Dev/debug helper** |

> After probing the live RP6 (Armada OS), confirm whether this unit boots via Stock UEFI (`EFI/BOOT/BOOTAA64.EFI`) or OpenABL. Either way, `grub-rp6.cfg` and the SD partition layout remain compatible.

## 2. Phased Implementation Steps

### Phase 1: Minimum Viable Build (Boot microSD to Shell) — *MVP · Initial Target*

1. Extract proprietary RP6 firmware from the existing Armada OS install (`ssh rp6`) into `firmware-staging/` using `./scripts/01-extract-firmware.sh --from-ssh rp6`.
2. Run `./scripts/02-build-kernel.sh` to cross-compile `Image`, modules, and `qcom/qcs8550-retroidpocket-rp6.dtb` (ensure `bc` is installed on the host).
3. Run `./scripts/03-build-audio.sh` (can be verified locally right away) to build `SM8550-RetroidPocket-I2S-tplg.bin` and stage the 3 UCM2 files.
4. Run `./scripts/04-build-sd-image.sh` to generate a GPT microSD image: `p1` is 512MiB FAT32 (`OMARCHY_ESP`), `p2` is ext4 (or `--fs btrfs`, `OMARCHY_ROOT`).
5. Enable `rp6-usb-gadget.service` (USB-C ECM `172.16.42.1/24`) and a Safe Debug GRUB entry (`modprobe.blacklist=msm`) by default so `dmesg` remains accessible over USB SSH even on a black screen.

**Acceptance criteria:** boots to `login:` (or reachable via USB SSH), `uname -a` shows `7.3.x-rp6`, and `lsblk` lists both `mmcblk0` and internal UFS (`sda..sdf`).

### Phase 2: Basic Desktop (Hyprland) & Input — *Graphics & Input*

- Install `mesa`, `vulkan-freedreno`, `hyprland`, `aquamarine`, `xdg-desktop-portal-hyprland`, a terminal, and `wvkbd` (on-screen keyboard).
- Confirm `/dev/dri/card0` (`msm`) and `renderD128` appear, and `dmesg | grep -iE "adreno|zap|msm"` shows no missing `a740_zap.mbn` / `a740_sqe.fw` / `gmu_gen70200.bin`.
- Apply `configs/hyprland-rp6.conf` to handle Visionox VTDR6130 panel rotation (native 1080×1920; DTS sets `rotation = <270>`, avoiding double rotation between DRM and Hyprland) and FocalTech `ft5452` touch coordinate alignment.
- Verify `RetroidPocket Gamepad` with `evtest` (`uart15`, VID `0x2020` / PID `0x3001`, `axis-range = 1024`).

**Acceptance criteria:** `hyprctl monitors` shows `DSI-1` in landscape at `1920x1080@120Hz`, `vulkaninfo` identifies Adreno 740 / Turnip, and touch input is accurate.

### Phase 3: Full Hardware (Audio, Wi-Fi/BT, Power, Fan, Gamepad) — *Full Hardware*

- **Audio:** integrate `rp6-audio-config` (`SM8550-RetroidPocket-I2S-tplg.bin` + UCM2) and `aw883xx_acf.bin`, start PipeWire/WirePlumber, and verify automatic switching across stereo speakers, 3.5mm headset, microphone, and USB-C DP audio.
- **Wi-Fi / BT:** `ath12k_pci` (`17cb:1107`, WCN7850 hw2.0) + `hci_uart`/`btqca` (`uart14`).
- **Thermal fan:** check DTS `pwm_fan` and 50°C–80°C active thermal trips (`/sys/class/hwmon/` and `cooling_device*`).
- **Power / DP / RGB:** `pmic-glink` (`qcom-battmgr-bat`), USB-C PD role switching and DP Alt Mode, `leds-htr3212` (`/sys/class/leds/l:*`, `r:*`), and `systemctl suspend` (`s2idle`) wake testing.
- **Gamepad desktop mapping:** deploy `inputplumber` (same stack as Armada/SteamOS) for one-button toggling between Gamepad mode and Desktop mouse/keyboard mode.

### Phase 4: Omarchy Package & UX Integration — *Omarchy Integration*

- Align with `omacom/omarchy` package lists: `omarchy-base.packages` + `omarchy-aarch64.packages` (`zram-generator`, `pipewire-jack`, `gst-plugin-pipewire`) + Qualcomm packages (`linux-firmware-qcom`, `vulkan-freedreno`; **exclude** Windows-only `qcom-firmware-extract` and laptop UKI `systemd-stub-omarchy`).
- Place handheld tuning in user overrides (`~/.config/hypr/`) so `omarchy update` stays clean: recommended `DSI-1` scale `1.5` (logical 1280×720), switching automatically to `1.0` on external displays.
- Keep `[platform]` at the top of `/etc/pacman.conf` and protect the RP6 kernel from being overwritten by laptop packages via `linux-omarchy-rp6`'s `provides`/`conflicts` (or `IgnorePkg`).
- Enable Btrfs + Snapper snapshots/rollbacks to reduce risk from experimental updates.

### Phase 5 (Optional): Steam / FEX / Gamescope Gaming Mode — *Optional Gaming*

- Because RP6 QCS8550 uses native **4KB memory pages**, it is simpler than Apple Silicon (16KB, which requires `aurora-userpages` / `muvm`). Follow Armada OS by using native `fex-emu` + an x86_64/x86 RootFS + thunking (forwarded to host `vulkan-freedreno` / Turnip) for Steam + Proton.
- Optionally add a standalone `gamescope-session` alongside the Omarchy Hyprland desktop.
- Do not install `omacom/omarchy-pkgs`'s `omarchy-steam-fex` directly, as it hard-depends on Apple Silicon-specific packages.

## 3. Key Technical Details & Caveats

### 3.1 Device Tree & Hardware Identification

- Primary files: `arch/arm64/boot/dts/qcom/qcs8550-retroidpocket-rp6.dts` and `qcs8550-retroidpocket-common.dtsi`.
- Identification properties: `compatible = "retroidpocket,rp6", "qcom,qcs8550", "qcom,sm8550";`, `qcom,msm-id = <603 0x20000>;`, `qcom,board-id = <0x1001f 0>;`.
- The stock UEFI only passes a minimal DTB lacking panel, power, audio, and gamepad nodes; **GRUB must explicitly specify `devicetree /dtbs/qcom/qcs8550-retroidpocket-rp6.dtb`** (or chainload `dtbloader` if switching to `systemd-boot`).

### 3.2 Complete Qualcomm Proprietary Firmware List

| Subsystem / Purpose | Target Path (under `/usr/lib/firmware/`) | Source |
|---|---|---|
| ADSP (audio, `pmic-glink` battery, PD/DP, sensors) | `qcom/sm8550/retroidpocket/rp6/adsp.mbn`<br>`qcom/sm8550/retroidpocket/rp6/adsp_dtb.mbn` | RP6 Armada OS / Android vendor |
| CDSP (compute DSP) | `qcom/sm8550/retroidpocket/cdsp.mbn`<br>`qcom/sm8550/retroidpocket/cdsp_dtb.mbn` | RP6 Armada OS / Android vendor |
| Adreno 740 Zap Shader (required for GPU) | `qcom/sm8550/retroidpocket/a740_zap.mbn` | RP6 Armada OS / Android vendor |
| AW88166 stereo speaker amplifier tuning | `qcom/sm8550/retroidpocket/rp6/aw883xx_acf.bin` | RP6 Armada OS / Android vendor |
| AudioReach DSP topology | `qcom/sm8550/SM8550-RetroidPocket-I2S-tplg.bin` | Built from `RetroidPocket/audioreach-topology` |
| GPU SQE / GMU, VPU, WCN7850 Wi-Fi/BT | `qcom/a740_sqe.fw`, `qcom/gmu_gen70200.bin`, `qcom/vpu/vpu30_4v.mbn`, `ath12k/WCN7850/hw2.0/*`, `qca/*` | `linux-firmware-qcom` + `linux-firmware-atheros` (supplement missing BDFs from Armada OS) |

> [!CAUTION]
> **Critical Dependency Warning**
>
> Missing `adsp.mbn` does not just break audio—it also disables **battery reporting, USB-C PD charging negotiation, and DP Alt Mode display output** (all routed via `pmic-glink` → ADSP).

### 3.3 Mesa / Adreno 740 & Panel Driver

- OpenGL uses `mesa` (Freedreno / FD740); Vulkan uses `vulkan-freedreno` (Turnip).
- When rebasing onto `linux-omarchy-aarch64`, preserve two critical DPU commits from `RetroidPocket/linux`: `b547718c` (`program MERGE_3D for command mode encoders`) and `f3f22547` (`split a CRTC over two mixers`). Without them, the 120Hz command-mode AMOLED will corrupt or stay black.
- Panel node: `compatible = "retroidpocket,rp6-panel"` (`panel-visionox-vtdr6130.c`), `rotation = <270>`; touchscreen: `focaltech,ft5452` (`touchscreen-size-x = 1080`, `y = 1920`, `touchscreen-inverted-y`, `no-regmap-bulk-read`).

### 3.4 AudioReach Topology + UCM2 Integration

- Build dependencies: `cmake`, `m4`, `alsa-utils` (providing `alsatplg`), `alsa-topology-conf`.
- Required kernel audio fixes (in `RetroidPocket/linux`): `q6apm-lpass` (start RX port on prepare), `soundwire/qcom` (allow max port number), `lpass-tx-macro` (SWR_MIC10/11 routing fix).
- DTS `sound { model = "SM8550-RetroidPocket-I2S"; }` must exactly match `ucm2/conf.d/sm8550/SM8550-RetroidPocket-I2S.conf`.
- Package separately as `rp6-audio-config`, adding only `RetroidPocket/SM8550/*` and matching `conf.d` files without overwriting upstream `alsa-ucm-conf` files.

### 3.5 RSInput Gamepad & Desktop Mapping

- UART15 attaches `compatible = "retroidpocket,rsinput"` (`CONFIG_SERIAL_DEV_BUS=y`, `CONFIG_JOYSTICK_RSINPUT=m`), powered by `vreg_bob2` + `enable-gpios = <&tlmm 12 GPIO_ACTIVE_HIGH>`.
- Device name: `"RetroidPocket Gamepad"`, VID `0x2020` / PID `0x3001`, `axis-range = 1024`.
- Pair `inputplumber` (userspace) with `99-rp6-gamepad.rules` (`/dev/uinput`) for hotkey switching between Gamepad and Desktop mouse/keyboard modes.

### 3.6 Power Management, Suspend & Charging

- Suspend supports `s2idle` only (not legacy S3); verify `/sys/power/mem_sleep` reads `[s2idle]`.
- Watch for `ath12k` (WCN7850) disconnects after resume; add a `systemd-sleep` hook or pull in Omarchy 7.3.8's `ath12k` fixes if needed.
- For high idle drain, inspect `/sys/kernel/debug/wakeup_sources` first, checking the `rsinput` MCU and PCIe ASPM states.
- Charging state is exposed by `qcom_battmgr` (via `pmic-glink`) at `/sys/class/power_supply/qcom-battmgr-bat`.

### 3.7 Omarchy aarch64 (`edge`) Compatibility

Use `configs/pacman-rp6-edge.conf` to pin `pkgs.omarchy.org/edge/$arch` and `arm-mirror.omarchy.org/$arch/$repo`. Do not mix with `mirror.archlinuxarm.org`; switch to `stable` + `arm-stable-mirror.omarchy.org` once the `stable` channel reaches full coverage.

## 4. Repository Structure & Script Assets

```text
omarchy-rp6/
├── README.md
├── .gitignore                         # Excludes build/, firmware-staging/, repo/, *.mbn/*.bin/*.tplg/*.img
├── docs/
│   ├── omarchy-rp6-porting-plan*.md   # This porting plan (en / zh-TW / zh-CN)
│   └── rp6-live-probe.txt             # (Generated) live probe dump from scripts/00-probe-rp6.sh
├── configs/
│   ├── pacman-rp6-edge.conf           # Omarchy aarch64 edge + [platform] repo
│   ├── kernel-rp6.fragment            # Layered onto linux-omarchy-aarch64 config.aarch64
│   ├── mkinitcpio-rp6.conf            # Required SM8550 SD/UFS/PMIC/Display modules
│   ├── grub-rp6.cfg                   # Non-destructive UEFI GRUB (explicit rp6.dtb + Safe Debug)
│   └── hyprland-rp6.conf              # Handheld scale/rotation/touch/external DP overrides
├── overlay/
│   ├── etc/systemd/zram-generator.conf
│   ├── etc/systemd/system/rp6-usb-gadget.service
│   ├── etc/udev/rules.d/99-rp6-gamepad.rules
│   └── usr/local/sbin/rp6-usb-gadget.sh
├── pkgbuilds/
│   ├── linux-omarchy-rp6/PKGBUILD     # RetroidPocket/linux v7.3 (provides linux-omarchy)
│   └── rp6-audio-config/PKGBUILD      # AudioReach .tplg + non-conflicting UCM2
└── scripts/
    ├── 00-probe-rp6.sh                # Read-only probe of running Armada OS (ssh rp6)
    ├── 01-extract-firmware.sh         # --from-ssh rp6 or --from-dir extraction + SHA256SUMS
    ├── 02-build-kernel.sh             # Cross-compile kernel, modules, and rp6.dtb
    ├── 03-build-audio.sh              # Build SM8550-RetroidPocket-I2S-tplg.bin + stage UCM2
    ├── 04-build-sd-image.sh           # pacstrap + qemu-aarch64-static to build flashable .img
    └── 05-flash-sd.sh                 # Safe flashing script with device confirmation prompt
```

### Key Boot Configuration Summary (`configs/grub-rp6.cfg`)

```text
menuentry "Omarchy RP6 (Mainline 7.3)" {
    linux /vmlinuz-linux-omarchy-rp6 \
        root=LABEL=OMARCHY_ROOT rw rootwait \
        allow_mismatched_32bit_el0 fw_devlink.strict=1 pcie_ports=compat \
        psi=1 cpufreq.default_governor=schedutil swiotlb=8192 \
        clk_ignore_unused pd_ignore_unused \
        fbcon=rotate:3 \
        console=tty0 console=ttyMSM0,115200n8 \
        loglevel=7
    initrd /initramfs-linux-omarchy-rp6.img
    devicetree /dtbs/qcom/qcs8550-retroidpocket-rp6.dtb
}
```

> [!NOTE]
> **Why keep `clk_ignore_unused pd_ignore_unused` during Phase 1?**
>
> On Qualcomm mainline, if drivers load late as modules, the kernel may gate off clocks or power domains enabled by the bootloader before mounting rootfs, causing a black screen or hang. Keep them during Phases 1–2 debugging and remove them after Phase 3 stabilizes to optimize idle power draw.

## 5. Risks & Alternative Approaches

| Risk / Challenge | Severity | Mitigation |
|---|---|---|
| Bricking via bad `abl_a`/`abl_b` flash (no public QFIL/EDL unbrick package) | High | Strictly stick to microSD dual-boot + stock UEFI (`VOL−`); if OpenABL is ever used, make full backups of `abl_a`/`abl_b` first. |
| Black screen at boot with no logs | Medium | Built-in Safe Debug GRUB entry (`modprobe.blacklist=msm`), USB-C ECM Gadget SSH (`172.16.42.1`), and external DP display fallback. |
| Missing or mismatched proprietary firmware | Medium | Back up directly from the working Armada OS (`ssh rp6`) with `SHA256SUMS`; keep excluded from git. |
| microSD random write bottleneck & wear | Medium | A2 card + `zram-generator` (zstd) + `noatime` + capped journald disk usage. |
| Hyprland ergonomics on a 5.5-inch screen | Low | Combine `inputplumber`, on-screen keyboard, and 1.5× scaling; automatically revert to full desktop layout when docked with external monitor/KB/mouse. |

### Pragmatic Trade-off Options

- **Option A (Lowest maintenance)**: keep Retroid's official kernel + Omarchy's official `arm-mirror` / `pkgs.omarchy.org` repos and Hyprland/CLI configs, skipping the `omacom/omarchy` laptop installer.
- **Option B (Dock-first bring-up)**: stabilize Omarchy in Phases 1–4 using a USB-C hub with external monitor, keyboard, and mouse first, then tune handheld mode (scaling, touch, RSInput, Gamescope) at the end.
- **Option C (Dual-card baseline)**: keep the working Armada OS microSD untouched as a hardware reference, and use a second A2 microSD exclusively for Omarchy RP6 development so you can swap back anytime to compare `dmesg`, audio, and performance.

## References

- [RetroidPocket/linux (retroidpocket/v7.3)](https://github.com/RetroidPocket/linux/tree/retroidpocket/v7.3)
- [RetroidPocket/audioreach-topology (v1.0.5)](https://github.com/RetroidPocket/audioreach-topology/tree/retroidpocket/v1.0.5)
- [RetroidPocket/alsa-ucm-conf (v1.2.16)](https://github.com/RetroidPocket/alsa-ucm-conf/tree/retroidpocket/v1.2.16)
- [omacom/omarchy-iso](https://github.com/omacom/omarchy-iso)
- [omacom/omarchy-pkgs](https://github.com/omacom/omarchy-pkgs)
- [armada-os/armada](https://github.com/armada-os/armada)
