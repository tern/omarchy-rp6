# AGY 交接手册｜Omarchy 移植至 Retroid Pocket 6

[English](AGY-HANDOFF.md) | [繁體中文](AGY-HANDOFF.zh-TW.md) | **简体中文**

**2026-12-24 · Phase 1、Phase 2 与 Phase 3（3A + 3B）全部真机验收通过。** RP6 已能通过原厂 UEFI（`VOL−`）由 microSD 非破坏性启动 `7.3.0-omarchy-rp6+ #5`，开机直接进入完整原生 **Omarchy 4.6.3**（`graphical.target` → `greetd` → `uwsm` → `Hyprland 0.57.2` → `Quickshell`），120Hz 正立横屏显示、双扬声器／PipeWire 音频、Bluetooth 5.4、WCN7850 Wi-Fi 7、GPU 加速、触控、手柄、电源模式与电量均自动就绪，system／user 失败服务均为 **0**。

## 接手位置

- 开发机为 x86_64 Omarchy 主机，工作目录为本项目根目录。目标机为 RP6（QCS8550／SM8550，aarch64）。[真机探测记录](rp6-live-probe.txt) 来自原有 Armada OS，仅供对照参考。
- 先读 [AGENTS.md](../AGENTS.md)，执行 `git status -sb` 与 `git diff`。所有启动变更都应保留原厂 UEFI 与 microSD 双系统流程，禁止写入内部存储、`abl_a` 或 `abl_b`。
- 完整路线见[移植规划书](omarchy-rp6-porting-plan.zh-CN.md)。

## 2026-12-24 真机验收结果（`7.3.0-omarchy-rp6+ #5`）

| 项目 | 真机状态 |
|---|---|
| 内核版本 | `7.3.0-omarchy-rp6+ #5` |
| 根文件系统 (`/`) | `/dev/mmcblk0p2` (`ext4`, `rw,noatime`, `OMARCHY_ROOT`) |
| 启动分区 (`/boot`) | `/dev/mmcblk0p1` (`vfat`, `OMARCHY_ESP`) |
| 屏幕输出 | Visionox VTDR6130 1080×1920 120Hz DSC AMOLED 正立横屏（`fbcon=rotate:3`, `TER16x32`），冷／热重启直接显示 `omarchy-rp6 login:`，`actual_brightness=4095`，无条纹花屏 |
| GPU / 固件 | Adreno A740 + GMU v4.1.9 已加载 |
| 账号与服务 | `<user>`（`uid=1000`, `wheel`）、`sudo`、`getty@tty1` 运行中、`systemctl --failed` 为 **0** |
| 连接与输入 | USB-C ECM `usb0`（`172.16.42.1/24`）免密码 SSH 正常、`wlp1s0` Wi-Fi 7 就绪、手柄 `js0` 与 `event0..4` 已检测 |

## 2026-12-24 Phase 2 真机验收结果

| 项目 | 真机状态 |
|---|---|
| Compositor | `Hyprland 0.57.2-27`（Lua 配置）+ `aquamarine 0.16.0`（`backend: drm`, `hardwareCursorsInUse: true`，启动后内核 0 条错误） |
| 屏幕方向与刷新率 | `DSI-1` `1080x1920@120.00Hz`、`scale=1.5`、`transform=1`（正立横屏，逻辑 `1280×720`） |
| GPU 加速 | `freedreno FD740` OpenGL 4.6 Core / OpenGL ES 3.2、`Turnip Adreno (TM) 740` Vulkan 1.4.363（Mesa 26.3.2） |
| 触控 | `generic ft5x06 (8d)`（FT5452），`input.touchdevice.transform = 1`，四象限点击切换精准 |
| 手柄 | `RetroidPocket Gamepad`（`rsinput`, `0x2020:0x3001`, `ABS_X/Y/RX/RY -1024..1024`, `ABS_Z/RZ 0..1491`, `event1` / `js0`） |
| 网络与时间 | `wlp1s0`（WCN7850 Wi-Fi 7）已连上 5GHz AP（10.5 MiB/s），`systemd-timesyncd` 已同步，Omarchy edge aarch64 + `omarchy-keyring` 已启用 |

## 2026-12-24 Phase 3（3A + 3B）真机验收结果

| 项目 | 真机状态 |
|---|---|
| 桌面与启动流程 | 2026-12-26 已通过 `omarchy-update -y` 升级至 `omarchy-4.6.3-1`（`omarchy-settings-4.6.3-1`、`hyprland 0.57.2-28`、`systemd 263-1`、`uwsm 0.28.0-1`、`linux-firmware-qcom 20261124-1`、`gamescope 3.17.4-1`）+ `Quickshell` + `uwsm` + `greetd`（`graphical.target` 自动登录 `tty1`），重启后确认 `/boot/EFI/BOOT/grub.cfg` SHA-256 未改动、11 个 RP6 专有固件均完好，system／user failed units 均为 **0**，pending migrations 为 **0**，无 polkit 弹窗 |
| 音频 | `snd-soc-aw88166`（`/etc/modules-load.d/rp6-audio.conf`）自动绑定 I2C `1-0034` / `1-0035`，`SM8550-RetroidPocket-I2S` + PipeWire / WirePlumber + RTKit 开机自动就绪（双扬声器 440Hz 实听通过、耳机与内置麦克风已注册） |
| 蓝牙 5.4 | `rp6-bt-bdaddr.service`（含 25s mgmt index 重试）开机自动设置 `hci0` 为固定本地管理地址 `02:52:50:XX:YY:ZZ`（由 `/sys/devices/soc0/serial_number` 哈希生成），`Powered: yes`，`bt-agent.service` active |
| 电源、温控与输入 | `upower`（`qcom-battmgr-bat` 6000mAh，42%／3.79V／33°C）、`omarchy-power-profiles-daemon`（`performance` / `balanced`）、`pwmfan`（`hwmon47` / `cooling_device4`）、`brightnessctl`（`ae94000.dsi.0` + `htr3212` RGB）、音量／亮度物理按键 |
| 启动与软件包保护 | `/etc/pacman.d/hooks/90-omarchy-boot-splash.hook` 与 `91-omarchy-initcpio-rebuild.hook` 屏蔽至 `/dev/null`、`/etc/mkinitcpio.conf.d/zz-rp6-hooks.conf` 锁定 `HOOKS` 与 `COMPRESSION="zstd"`、`/etc/polkit-1/rules.d/50-rp6-networkmanager.rules`（保留 `0750 root:polkitd`）、`/boot/EFI/BOOT/grub.cfg` SHA-256 全程未改动 |
| 补齐运行期软件包 | `qt6-imageformats`（`.webp` 壁纸）、`bluez-tools`（`bt-agent`）、`omarchy-power-profiles-daemon`、`python-gobject`（`screensaver.py`） |

## 已持久化的内核补丁与镜像信息

所有 7 份验证过的内核补丁已导出至 `patches/kernel/`，并由 [02-build-kernel.sh](../scripts/02-build-kernel.sh) 在构建时自动幂等应用（`git apply --reverse --check`）：

1. `0001-iommu-arm-smmu-qcom-add-sm8550-mdss-identity-domain.patch` — 加入 `qcom,sm8550-mdss` 至 `qcom_smmu_client_of_match`，避免 `15000000.iommu` `SID=0x1c00` context fault。
2. `0002-clk-qcom-dispcc-sm8550-enable-parent-for-mdp-rcg.patch` — Armada/ROCKNIX `0002`：`disp_cc_mdss_mdp_clk_src` 启用 `CLK_OPS_PARENT_ENABLE`。
3. `0003-drm-msm-dpu-reset-dsc-cmn-main-cnf-on-disable.patch` — Armada/ROCKNIX `0010` hunk 7：停用 DSC 1.2 时清除 `DSC_CMN_MAIN_CNF`。
4. `0004-drm-msm-dsi-reparent-byte-pixel-src-to-xo-on-disable.patch` — Armada/ROCKNIX `0048`：DSI 关闭时将 byte/pixel 时钟源切回 XO。
5. `0005-drm-msm-dsi-phy-7nm-init-pll-system-muxes-on-enable.patch` — **关键修复（Armada `0048b`，修复 Linux 7.3 回归 `cb55f39bf7b1`）**：在 `dsi_7nm_phy_enable()` 设置 `pll->pll_enable_cnt = 1` 时写入 `REG_DSI_7nm_PHY_PLL_SYSTEM_MUXES = 0xc0` 并 `ndelay(250)`。
6. `0006-drm-panel-vtdr6130-align-rp6-init-with-armada.patch` — 对齐 Armada 的 RP6 Visionox VTDR6130 初始化序列、延迟与 `MIPI_DSI_MODE_LPM`。
7. `0007-arm64-dts-qcom-rp6-add-back-paddle-keys.patch` — 比照 Armada OS，将背面 M1/M2 按键注册为 `gpio-keys`（GPIO 57 `BTN_Z`、GPIO 58 `BTN_C`）。

> `qcs8550-retroidpocket-rp6.dts` 的面板供电（`vdd_disp_1v8` / `vdd_disp_2v8`）维持不加 `regulator-boot-on`，让 `regulator-fixed` 在 `msm_dpu` 首次启用前能完整断电重置面板电源，冷启动即可直接点亮屏幕，无需手动执行 DPMS off→on；现行 `0007` 补丁仅新增背面按键 `gpio-keys` 节点。

此外，[kernel-rp6.fragment](../configs/kernel-rp6.fragment) 已将 `CONFIG_DRM_MSM`、`CONFIG_DRM_PANEL_VISIONOX_VTDR6130` 与 `CONFIG_QRTR` / `CONFIG_QCOM_PD_MAPPER` 等完整依赖链编入内核（`=y`），让 `msm_dpu` 于 `t=0.717s` 提前绑定，同时维持 `CONFIG_IOMMU_DEFAULT_DMA_STRICT=y`。

| 项目 | 当前基线 |
|---|---|
| 镜像 | `build/omarchy-rp6-phase1.img`，16 GiB，权限 600 |
| SHA-256（已同步清理版） | `dcc540e6f19ea2688623f62685554d6a75a2b6bcca57281ea7c3105a0699b86c` |
| 启动 | GPT、512 MiB FAT32 `OMARCHY_ESP`、ext4 `OMARCHY_ROOT`、ARM64 GRUB |
| GRUB 默认参数 | 主菜单：`fbcon=rotate:3 fbcon=font:TER16x32`、`console=ttyMSM0,115200n8`、`quiet splash loglevel=3 plymouth.ignore-serial-consoles systemd.show_status=0 rd.systemd.show_status=0 vt.global_cursor_default=0`。面板不是控制台，所以启动文字不出现，Plymouth 显示 Omarchy logo（2026-12-25 实机确认）。完整日志仍在 `dmesg` / `journalctl -k`。Safe Debug 保留 `console=tty0`、`earlycon=efifb` 与 `loglevel=7`。 |

## 常用脚本

- [09-usb-ssh-rp6.sh](../scripts/09-usb-ssh-rp6.sh)：通过 NetworkManager 创建持久性 `rp6-usb-debug`（`172.16.42.2/24` ↔ RP6 `172.16.42.1/24`）并连接 SSH。
- [11-finalize-rp6-phase1.sh](../scripts/11-finalize-rp6-phase1.sh)：通过 USB-C SSH 清理 RP6 上的临时诊断服务与 `rp6debug` hook、更新 GRUB／`/boot/dtbs/qcom/qcs8550-retroidpocket-rp6.dtb`（若 `mkinitcpio.conf` 未变更则跳过 initramfs 重建）并重启。
- [06-sync-sd-boot.sh](../scripts/06-sync-sd-boot.sh) / [07-rebuild-and-sync-sd.sh](../scripts/07-rebuild-and-sync-sd.sh)：需要离线同步 microSD 时使用。
- [hyprland-rp6.lua](../configs/hyprland-rp6.lua)：Hyprland 0.57+ Lua 配置（注意 Wayland `transform` 为逆时针，正立横屏为 `transform = 1`，不同于 `fbcon=rotate:3`）。
- [12-phase2-bootstrap.sh](../scripts/12-phase2-bootstrap.sh)：同步时间、应用安静的 Plymouth 启动画面 GRUB 配置、连接 Wi-Fi 7、配置 Omarchy edge 软件源并安装 Hyprland 与测试工具。
- [13-phase2-launch-hyprland.sh](../scripts/13-phase2-launch-hyprland.sh)：通过 `systemd-run`（`PAMName=login`）在 `tty1` 启动／停止 Hyprland 并抓取 `grim` 截图。
- [14-phase2-test-input.sh](../scripts/14-phase2-test-input.sh)：通过 `evtest` 验证手柄（`RetroidPocket Gamepad`）或触控（FT5452）原始事件。
- [15-phase3-audio-bt.sh](../scripts/15-phase3-audio-bt.sh)：加载／持久化 `snd-soc-aw88166`、安装 PipeWire / WirePlumber / BlueZ / `brightnessctl` 并验证音频硬件。
- [16-phase3-bt-polish.sh](../scripts/16-phase3-bt-polish.sh)：安装 `rtkit` / `upower`、部署 `rp6-bt-bdaddr.service` 与音量／亮度物理按键。
- [17-phase3-omarchy-desktop.sh](../scripts/17-phase3-omarchy-desktop.sh)：屏蔽 Omarchy 启动 hook、安装 `zz-rp6-hooks.conf` 与 polkit 规则、安装完整原生 `omarchy` 与运行期软件包、初始化 migration baseline、配置 `greetd` + `graphical.target` 并验证桌面上线。
- [18-phase3-omarchy-polish.sh](../scripts/18-phase3-omarchy-polish.sh)：在真机上补齐与验证 Phase 3B 保护规则、运行期软件包、migration baseline、`graphical.target` 与 `rp6-bt-bdaddr.sh` 重试逻辑（支持 USB-C／Wi-Fi 自动检测与 `--reboot`）。
- [19-phase4-expand-rootfs.sh](../scripts/19-phase4-expand-rootfs.sh)：在真机在线安全扩容 microSD `OMARCHY_ROOT`（`/dev/mmcblk0p2`）与 `ext4`/`btrfs` 文件系统至完整容量（严格排除内部 UFS `/dev/sd*`，支持 `--dry-run` 与 `--host`）。
- [20-phase4-handheld-ux.sh](../scripts/20-phase4-handheld-ux.sh)：部署 Phase 4B 掌机体验（`squeekboard`、`inputplumber`、`gtk-layer-shell`、`fcitx5-rime`、`rime-bopomofo`、`wayvnc`、`rp6-osk-toggle` / `rp6-osk-layout` / `rp6-ime-toggle` / `rp6-ime-candidates` / `rp6-keyboard-theme` / `rp6-input-mode` / `rp6-fan-status` / `rp6-screen-off` / `rp6-backlight` / `rp6-mirror`、`rp6-backlight.service`、`rp6-ime-candidates.service`、`rp6-mirror-firewall.service`、`90-rp6-backlight.rules`、`60-rp6-io-scheduler.rules` 搭配 pacman `NoExtract`、`90-rp6-iio.rules`、Hyprland 快捷键与外观、`10-rp6-s2idle.conf` 及 `rp6-s2idle-cpuidle`）。
- [21-phase4-steam-fex.sh](../scripts/21-phase4-steam-fex.sh)：安装并验证原生 4 KiB ARM64 Steam + FEX-Emu（搭配 `--with-emulators` 可选装 RetroArch / PPSSPP）。
- [22-phase4-verify-peripherals.sh](../scripts/22-phase4-verify-peripherals.sh)：检查与测试 USB-C DP Alt Mode、PipeWire 音频输入输出（`--audio-test`、`--mic-test`）及 `s2idle`（`--diagnose-s2idle`、`--test-s2idle`）。
- [23-mirror-rp6.sh](../scripts/23-mirror-rp6.sh)：通过 USB-C 或 Tailscale 按需启动 `wayvnc` 屏幕镜像（Wi-Fi LAN 的 TCP/5900 由 nftables 封锁）。
- [24-phase4-voice-io.sh](../scripts/24-phase4-voice-io.sh)：部署中文语音读写（`voxtype-bin 1.4.0` CPU `SenseVoiceSmall-Q8_0.gguf` + `opencc s2twp`、双轨 `rp6-tts` `edge-tts >= 7.4.3`／离线 `sherpa-onnx v2.0.4` `matcha-icefall-zh-baker`、48 kHz PipeWire RNNoise 虚拟麦克风源与 `Start` → `XF86Launch5` Push-to-Talk 绑定）。
- Phase 3B / 4 配置文件：`configs/omarchy-hypr/{monitors,input,looknfeel,autostart,bindings}.lua`、`configs/polkit/{50-rp6-networkmanager,50-rp6-suspend}.rules`、`overlay/etc/greetd/config.toml`、`overlay/etc/mkinitcpio.conf.d/zz-rp6-hooks.conf`、`overlay/etc/nftables.d/rp6-mirror-only.nft`、`overlay/etc/pipewire/pipewire.conf.d/90-rp6-rnnoise.conf`、`overlay/etc/systemd/system/rp6-mirror-firewall.service`、`overlay/etc/systemd/user/{rp6-backlight,rp6-ime-candidates}.service`、`overlay/etc/udev/rules.d/{60-rp6-io-scheduler,90-rp6-backlight,90-rp6-iio}.rules`、`overlay/usr/local/bin/{rp6-screen-off,rp6-backlight,rp6-ime-toggle,rp6-ime-candidates,rp6-keyboard-theme,rp6-osk-layout,rp6-mirror,rp6-tts,rp6-voice-input,rp6-voice-postprocess}`、`overlay/usr/local/share/rp6/{hooks/50-rp6-keyboard,rime/,squeekboard/keyboards/,voxtype/config.toml.template}`、`overlay/usr/local/share/{applications/rp6-screen-off.desktop,applications/rp6-tts.desktop,icons/rp6-screen-off.svg}`、`overlay/usr/local/sbin/rp6-bt-bdaddr.sh`、`overlay/usr/lib/systemd/system-sleep/rp6-s2idle-cpuidle`。

## Phase 4 下一步

1. ~~扩容 `OMARCHY_ROOT` 分区与文件系统至 1 TB microSD 完整容量（当前为 16 GiB 镜像大小）。~~ **已完成（2026-12-24）**：通过 `19-phase4-expand-rootfs.sh` 在线扩容至 `953.1 GiB`（`df -h /` `938G` 总量、`895G` 可用），`sfdisk --verify` 无错误，`/boot/EFI/BOOT/grub.cfg` 未改动。
2. 掌机操作体验优化：
   - **休眠与唤醒（`s2idle`）— 已在真机验证通过（2026-12-24）**：定位到 SM8550 在 `s2idle` 下进入 `cpuidle/state1`（`cpu-sleep-*-0` PSCI/RPMh 深睡）会导致卡死或重启；已新增 [rp6-s2idle-cpuidle](../overlay/usr/lib/systemd/system-sleep/rp6-s2idle-cpuidle) 在 `pre`/`post` 休眠期间暂时切换 `state1`，并新增 [50-rp6-suspend.rules](../configs/polkit/50-rp6-suspend.rules) 允许 `wheel` 经 SSH 免密码执行 `systemctl suspend`。已完成 SSH 休眠与电源键唤醒实测（唤醒后 `state1/disable` 自动恢复为 `0`）。
   - **桌面操作 — 已在真机确认（2026-12-28）**：摇杆、面键与右摇杆点击双向切换桌面／手柄均正常。更新后的 `rp6-desktop.yaml` 将 `M2`（`RightPaddle1`）改绑 `Super+W`（关闭当前窗口）、`X`（`West`）改绑 `Backspace`、`Start` 改绑 `KeyF14`（XKB `XF86Launch5` Push-to-Talk 语音听写）。Hyprland 登录时执行 `rp6-input-mode desktop`，开机保持在 **RP6 Desktop**。
   - **背面按键 — M1/M2 已于 Desktop 模式绑定**：`patches/kernel/0007-arm64-dts-qcom-rp6-add-back-paddle-keys.patch` 把 M1/M2 做成 gpio-keys（GPIO 57 `BTN_Z`、GPIO 58 `BTN_C`）。正在运行的 DTB 已有这两个节点。Desktop 模式把 M1 对应到 `Super+Ctrl+T`、M2（`RightPaddle1`）对应到 `Super+W`（关闭窗口，2026-12-28 真机验证通过）；键盘 `SUPER+ALT+W` 仍保留循环切换工作区 1–5。Gamepad 模式保留 M2 为 `RightPaddle1`。
   - **Dock 关闭屏幕（`rp6-screen-off`）— 已部署并通过 DPMS 测试（2026-12-26，`37099bc`；后续更新 `11a5426`、`3f35839`）**：已固定于 Omarchy Dock，并绑定短按**电源键**（`XF86PowerOff`）与 **`SUPER + ALT + O`**；运行期临时停用触控、取得 ScreenSaver idle/lock inhibit、通过 `hl.dsp.dpms` 搭配 `set_dpms_with_retry()`（5×150 ms）关闭 `DSI-1`、自动切换 `quiet` 风扇模式（`--fan-mode quiet`），并于按键或摇杆唤醒时恢复 `balanced`（`--wake-fan-mode balanced`）且含 `1.5 秒` 防误触冷却（`rp6-screen-off.woke`）。`rp6.launcher` 另会监听 `~/.config/omarchy/shell.json` 的 `idle.screenOff`（RP6 真机设为 `600` 秒；已用 3 秒触发实测验证），而 `configs/omarchy-hypr/looknfeel.lua` 对 `^steam_app_.*` 设置 `idle_inhibit = "focus"`。自动化 DPMS 关／开循环已验证；真机按键／摇杆唤醒手感待确认。
   - **`rp6.launcher` 视口比例自适应（`c40e6c2`）— 已验证（2026-12-29）**：按窗口宽高动态缩放卡片尺寸并避免缺少 CJK 字形，解决 `2.0×` 缩放（`960×540`）下的图标拥挤与文字裁切。
   - **启动速度优化 — 已验证（2026-12-26，`ad0d127`）**：GRUB `timeout=1`（真机 `/boot/EFI/BOOT/grub.cfg` SHA-256 为 `248d217e8d54cf2fdb6b4d2b22fd10cbdd9bca2c5a11b6dcca680220b1fe2478`）、`zstd` initramfs（`zz-rp6-hooks.conf`）、`/boot` `x-systemd.automount`，并将 `rp6-usb-gadget.service` 移出 `Before=network.target sshd.service`。重启验证 `graphical.target` 由 `10.4s` 降至 `8.4s`（总启动约 `22.1s → 19.2s`）。
   - **屏幕键盘与触控选字栏 — 已在 Firefox 真机验证（2026-12-26，`37099bc`、`7c98c13`、`795eb94`）**：
     - `rp6-keyboard-theme` + `50-rp6-keyboard` hook 按当前 Omarchy `colors.toml` 与等宽字体自动生成 Squeekboard CSS。
     - 共 12 份布局（默认双手分栏 `470 + 320 空白间距 + 470` 横跨 `1280×270`，可通过 `rp6-osk-layout` `F8` 即时切换居中模式；涵盖英文、大千注音、行列30 的标准与 `terminal/` 版）。操作栏使用限定于 Squeekboard 的 `F8`–`F12`（`keymap_idx = 0`），注音与行列按键改以 `text:` 输出，避免 Hyprland + `fcitx5` 缓存错误的 XKB keymap。
     - `rp6-ime-candidates`（`gtk-layer-shell` Kimpanel `org.kde.impanel`，`rp6-ime-candidates.service`）在屏幕键盘正上方停靠触控选字栏（`y=400, h=50`、`KeyboardMode.NONE`），支持直接点击选字与 `◀`/`▶` 翻页且不抢焦点。
     - 默认三段循环改为 `keyboard-us` → `rime`（`fcitx5-rime` + `rime-bopomofo` 的 `bopomofo_tw`）→ `array`，注音可即时自动弹出选字栏并一键上字，同时支持连续打词。已在 Firefox 实测验证（`你好`、`妳`、`ㄅㄚˉ`、行列30 `渭`）。
     - 已知限制：`fcitx5` 运行时因 Hyprland `CInputMethodKeyboardGrabV2` 缓存 `keymap_idx = 0`，英文模式点击 `Shift`（`keymap_idx = 1`）仍会输出小写。
   - **按需屏幕镜像（`rp6-mirror`）— 已验证（2026-12-26，`37099bc`）**：`wayvnc --max-fps=30` 仅绑定 USB-C（`172.16.42.1`）或 `tailscale0`，并以 `rp6-mirror-only.nft` + `rp6-mirror-firewall.service` 封锁 Wi-Fi LAN 的 TCP/5900；搭配开发机脚本 `scripts/23-mirror-rp6.sh`。
   - **背光亮度持久化（`rp6-backlight.service`）— 已验证（2026-12-26）**：已 mask 开机早期会返回 `EINVAL` 的 `systemd-backlight@backlight:ae94000.dsi.0.service`；新增绑定 `graphical-session.target` 的 `rp6-backlight` user 服务与 `90-rp6-backlight.rules`（赋予 `video` 组写入权限）。保存／恢复循环已验证且 `systemctl --failed` 为 **0**；跨重启亮度恢复待真机确认。
   - **启动日志清理 — 已验证（2026-12-26）**：以 `60-rp6-io-scheduler.rules` 搭配 pacman `NoExtract` 取代 `60-omarchy-io-scheduler.rules`，跳过内部 UFS（`*ufshc*`）共享 tagset 的 `EBUSY` 错误并保留 `mmcblk0` 使用 `kyber`；新增 `90-rp6-iio.rules`（将 `spmi-adc5-gen3` PMIC ADC 标记为 `ID_INPUT=0`），消除 InputPlumber 30 次重试超时警告。
   - **省电启动参数评估（2026-12-26）**：目前维持 `configs/grub-rp6.cfg` 中的 `clk_ignore_unused pd_ignore_unused regulator_ignore_unused`（`gcc-sm8550` / `gpu_cc-sm8550` 仍因 `3d6a000.gmu` 维持 `sync_state()` pending，且 `1c00000.pcie`、`wcn7850-pmu`、`3d00000.gpu` 使用 dummy regulator）。
   - **风扇曲线、zram 与 journald — 已验证（2026-12-26）**：
     - 新增 [rp6-fand](../overlay/usr/local/sbin/rp6-fand)、[rp6-fan-mode](../overlay/usr/local/bin/rp6-fan-mode) 与 [rp6-fand.service](../overlay/etc/systemd/system/rp6-fand.service)，支持 `quiet` / `balanced`（默认）/ `performance` / `auto` 四档、3°C 迟滞（汇总 `cpuss0..3`、`gpuss-0/1/2/7`、`cpu7-top` 最高温）、≥85°C 强制高转速，以及安全释放（正常切回 `auto` 时对齐 DTS 阶梯；异常退出或 ≥70°C 保底 PWM 220）。真机验证：`performance` `pwm1=50` / `1627 RPM`、`auto`（42.6°C）立即降至 `pwm1=0` / `117 RPM` 减速中、`balanced`（42.2°C）`0 RPM` /（45.7°C）`pwm1=75` / `498 RPM`。
     - 已安装 `zram-generator 1.2.1-1`（由 `omarchy-settings` 的 `90-omarchy.conf` 提供 `5.6G` `lzo-rle`、`priority=100`、`discard=pages`），并应用 [99-rp6-zram.conf](../overlay/etc/sysctl.d/99-rp6-zram.conf)（`vm.swappiness=180`、`vm.page-cluster=0`）。
     - 已部署 [50-rp6-size.conf](../overlay/etc/systemd/journald.conf.d/50-rp6-size.conf)（`SystemMaxUse=64M`、`RuntimeMaxUse=32M`、`MaxRetentionSec=14day`），日志容量由 `102M` 缩减至 `61.3M`。
   - **大图标掌机启动器与游戏模式 — 已验证（2026-12-26）**：
     - 新增 Omarchy 原生插件 `rp6.launcher`（位于 `overlay/usr/local/share/rp6/plugins/rp6.launcher/`，部署时复制为常规文件至 `~/.config/omarchy/plugins/rp6.launcher/`），绑定 `SUPER + SHIFT + L`、加入顶部栏并固定于 Dock（`rp6-launcher.desktop`）。通过 `omarchy-plugin-validate` 与 `omarchy-agent-look-plugin`（0 错误），并以 `grim` 真机截图确认排版（`docs/images/rp6-launcher.png`）。
     - 新增 [rp6-gaming-mode](../overlay/usr/local/bin/rp6-gaming-mode)（`steam` Big Picture / `retroarch` / `ppsspp` 全屏启动，自动隐藏 OSK、切 `gamepad` 与 `performance` 风扇并于退出时还原）、[rp6-launcher-toggle](../overlay/usr/local/bin/rp6-launcher-toggle) 与 [rp6-ui-scale](../overlay/usr/local/bin/rp6-ui-scale)（实测 `DSI-1` `1.5×` ↔ `2.0×` 即时切换正常；Agent 窗口对比截图：`docs/images/rp6-agent-scale-15x.png`、`docs/images/rp6-agent-scale-2x.png`）。
   - **中文语音读写（`24-phase4-voice-io.sh`）— 真机验证通过（2026-12-28）**：
     - 完整调研报告见 [rp6-zh-voice-io-report.html](rp6-zh-voice-io-report.html)；语音输入录音 OSD 真机截图见 `docs/images/rp6-voice-dictation.png`。
     - 已部署 `voxtype-bin 1.4.0-1`（纯 CPU `neon-i8mm`，不开 Vulkan；`engine = "gguf"`、`model = "SenseVoiceSmall-Q8_0.gguf"`、`architecture = "sensevoice"`）、`rp6-voice-postprocess`（剥标签＋单次 `opencc -c s2twp.json`）、`rp6-voice-input`（启动录音时自动停止 TTS 并隐藏 Squeekboard）、`rp6-tts`（在线 `edge-tts 7.4.3` `zh-TW-HsiaoChenNeural`／`YunJheNeural` 备选＋离线 `sherpa-onnx v2.0.4` `matcha-icefall-zh-baker`＋`vocos-22khz-univ.onnx`），以及可选 48 kHz PipeWire `rp6_rnnoise_source`（`90-rp6-rnnoise.conf`）。
     - 关键修复：InputPlumber `KeyF14`（evdev `184`／`<FK14>` `192`）在默认 XKB `us` keymap 下对应 **`XF86Launch5`**，故 `configs/omarchy-hypr/bindings.lua` 以 `o.bind_hold("XF86Launch5", ...)` 绑定右上方 `Start` Push-to-Talk（另附 `SUPER+SHIFT+V` 切换与 `SUPER+SHIFT+R` 朗读）。
     - 真机数据：`SenseVoiceSmall-Q8_0.gguf` 加载 `0.19s`、识别 `6.86s` 音频耗时 `0.24s`（`RTF=0.073`，含 CLI 启动 `0.50s`）；`edge-tts 7.4.3` 合成 `6.86s` MP3 耗时 `2.88s`（`41,184 B`）；离线 Matcha 合成 `2.78s` WAV 耗时 `1.31s`（`RTF=0.472`，`122,518 B`）；`rp6-voice-postprocess` 将 `<|zh|><|NEUTRAL|><|Speech|>软件和算法测试` 转为 `軟體和演算法測試`。真机按键测试 `Start`、`M2`、`X` 均正常，system/user failed units 为 `0/0`，GRUB SHA-256 未变动（`248d217e...`）。
   - **尚未完成**：选配修复 Squeekboard 英文模式在 `fcitx5` 运行时的 `Shift` 大写输出，以及真机确认 `rp6-screen-off` 按键／摇杆唤醒手感与 `rp6-backlight.service` 跨重启亮度恢复。
3. 外接扩展与游戏 — **FEX Turnip Vulkan、模拟器与 Steam 游戏启动已验证；有线周边待实测**（2026-12-29）：
   - 已安装：`steam 1.0.0.87-4`、`fex-emu` / `fex-emu-steam 2611.1.r20261207.f6abfc287b-2`、`retroarch 1.22.2-6` 与 `ppsspp 1.20.4-4`。
   - **FEX Turnip Vulkan 已修复（2026-12-26）**：因 Omarchy 的 Aurora `fex-emu` 构建设为 `-DBUILD_THUNKS=OFF`（无 host/guest thunk `.so`），[21-phase4-steam-fex.sh](../scripts/21-phase4-steam-fex.sh) 改通过 [rp6-fex-mesa-setup](../overlay/usr/local/sbin/rp6-fex-mesa-setup)、[rp6-fex-mesa.service](../overlay/etc/systemd/system/rp6-fex-mesa.service) 与 [60-rp6-fex.conf](../overlay/etc/environment.d/60-rp6-fex.conf) 在 `fex-emu-rootfs-arch` 上叠加官方 Arch x86_64/i686 `vulkan-freedreno` + `mesa` + `libdisplay-info` + implicit layers。实测 `FEXBash -c 'vulkaninfo --summary'` 成功识别 `Turnip Adreno (TM) 740`（`turnip Mesa driver`、`Mesa 26.3.1-arch1.3`、API `1.4.363`），且 x86-64 与 i386 双架构 `libvulkan_freedreno.so` 均就绪。
   - **内置麦克风已验证（2026-12-26）**：`22-phase4-verify-peripherals.sh --host rp6 --mic-test` 收音结果为 `MIC_TEST: frames=117760 peak=19143/32767`。
   - **Steam + Proton Experimental (ARM64) 游戏启动已验证（2026-12-29）**：《群侠传：幸存者》（AppID `4957110`，Godot 4.6.1 `gl_compatibility` OpenGL x86_64）已于 `steam -silent` 与 Steam Big Picture 下实测启动（`SteamLinuxRuntime_4-arm64` + `Proton Experimental (ARM64)` + Freedreno FD740 OpenGL 4.6）。`steamclient64.dll`、`gameoverlayrenderer64.dll`、`libqx_native`、云存档与 PipeWire 48 kHz 音频均运行正常；首次 138 个 shader 预热（约 10–15 秒灰画面＋20–35 秒编译）完成后，后续从 Big Picture 启动约 7 秒即可稳定 60 FPS（`low1_ms: 16.8`）进入开场动画。已于 `04-build-sd-image.sh`、`21-phase4-steam-fex.sh` 与 RP6 真机补齐 `en_US.UTF-8` locale 以消除 `pv-locale-gen` 延迟（`SteamLinuxRuntime_4-arm64/_v2-entry-point -- /usr/bin/true` 实测 `0.695s`、0 警告），并更新 `configs/omarchy-hypr/looknfeel.lua` 匹配 `^Steam Big Picture (Mode|模式)$`，加上 `tile = true` 与 `window.active` 自动拉回全屏（修复退出游戏后掉成屏幕外浮动窗口的问题；注：真机 `~/.config/hypr/looknfeel.lua` 另有 `cursor.no_hardware_cursors = true`，重跑 `21-phase4-steam-fex.sh` 会整文件覆盖）。另已通过 `omarchy language zh-TW` 切换真机 Omarchy 界面为繁体中文，并在 `18-phase3-omarchy-polish.sh` 补上 `omarchy-language seed zh-TW`。
   - **Decky Loader `v4.0.0` ARM64 与 `RP6 Agent Doctor` 已验证（2026-12-29）**：通过 [25-phase4-decky-agent-doctor.sh](../scripts/25-phase4-decky-agent-doctor.sh) 部署（`/home/tern/homebrew/services/PluginLoader`、`plugin_loader.service`、`~/.local/share/Steam/.cef-enable-remote-debugging`；独立仓库位于 [tern/decky-agent-doctor](https://github.com/tern/decky-agent-doctor)）。真机于 AppID `4957110` 注入 `WINEDLLOVERRIDES=opengl32=d`（复现 `Unable to initialize video driver` 弹窗）测试：`RP6 Agent Doctor` 收集 Proton／Steam／引擎／系统诊断信息，`codex` 约 18 秒诊断出根因，应用其建议的启动选项修复后恢复 Freedreno FD740 OpenGL 4.6 正常启动（`grok` 在完整诊断包上 120 秒超时；`agy` 需交互式登录；`steam_env.py` 会自动创建并 `chown` `PROTON_LOG_DIR`，且收集映射中的 Hyprland 窗口标题）。
   - **24 / 24 Steam 游戏启动验证通过（2026-12-31，`639055b`、`59a4921`）**：在 [60-rp6-fex.conf](../overlay/etc/environment.d/60-rp6-fex.conf) 补上 `STEAM_COMPAT_GRAPHICS_PROVIDER`（修复 5 款 FEX x86-64 Linux 游戏），并在 [21-phase4-steam-fex.sh](../scripts/21-phase4-steam-fex.sh) 补建 `~/.steam/sdk{64,32}` symlinks（修复 *Astral Ascent* `1280930`）。通过 `RP6 Agent Doctor`（`codex`）诊断并修复 *Into the Breach*（`590380` → `SteamLinuxRuntime_sniper`）与 *Hades II*（`1145350` → `VKD3D_FEATURE_LEVEL=12_1 %command%`）。完整名单见 [tested-games.zh-CN.md](tested-games.zh-CN.md)。
   - **内核 `drm/msm` GPU 恢复死锁已根治（`7.3.0-omarchy-rp6+ #6`，2026-12-31）**：查明 `2026-12-31 00:02` `gpu-worker:144` 与 `irq/23-arm-smmu:145` 在 `gpu->lock`／`fault_coredump_done` 上的 AB-BA 死锁。新增补丁 [0008](../patches/kernel/0008-drm-msm-avoid-fault-coredump-deadlock-during-recovery.patch)（`gpu->recovering` 标志＋`adreno_fault_handler` 改用 `mutex_trylock(&gpu->lock)`）与 [0009](../patches/kernel/0009-drm-msm-free-crash-state-asynchronously.patch)（`msm_gpu_crashstate_free_worker` 延后至 `system_dfl_wq` 异步释放），更新 `pkgbuilds/linux-omarchy-rp6/PKGBUILD` 至 `pkgrel=3`，部署至 RP6（旧启动文件备份于 `/var/backups/rp6-kernel-prev/`）并真机启动验证进入 `#6`（`/proc/kallsyms` 已确认修补符号、`0/0` failed units、`grub.cfg` SHA-256 未变动 `248d217e...`）。
   - **Phase 5 独立 Gamescope 游戏模式会话 — 已真机验证通过（2027-01-01）**：新增 [26-phase5-gamescope-session.sh](../scripts/26-phase5-gamescope-session.sh)、`overlay/etc/greetd/config-gamescope.toml`、`overlay/etc/sudoers.d/50-rp6-session-restart`、`overlay/usr/local/sbin/rp6-session-restart`、`overlay/usr/local/bin/{rp6-session-launcher,rp6-gamescope-session,rp6-session-select,steamos-session-select}` 与 `overlay/usr/local/share/applications/rp6-gamescope-mode.desktop`，并更新 `rp6.launcher` 显示“独立游戏模式”入口（默认开机维持 `desktop`，可通过 `rp6-session-select set-default gamescope` 更改）。
     - **真机关键细节**：stock `gamescope 3.17.4-1` 在 RP6 无 EDID `DSI-1` 上可直接以 `--backend drm --prefer-output '*,DSI-1' --force-orientation left -W 1920 -H 1080 -r 120` 启动（无需 `--force-composition-rotation`，Turnip Adreno 740 + `generic ft5x06 (8d)` 触控绑定正常）。其进程 `comm` 为 `gamescope-wl`。`rp6-session-restart` 直接停止并启动 `greetd.service`（避免先 `uwsm stop` 触发 `agreety` 30 秒超时）。`-steamos3` 会把 `package/beta` 改写为过时的 `steamdeck_stable`（`1792618285`），因此 `rp6-gamescope-session` 显式传入 `-clientbeta linux_arm64_stable`（`1797911173`）并于退出时通过 `sync_steam_beta_channel()` 写回 `package/beta`。
     - **MIPI DSI 黑屏竞态修复**：首次真机手动切换时曾遇有声音但黑屏（`dsi_cmds2buf_tx ret=-110`、`failed to enable backlight: -110`、`enc35 frame done timeout`）。已修复三处：`rp6-session-restart` 停止 `greetd` 后等待最多 8 秒至 `Hyprland`/`gamescope-wl`/`gamescope` 完全退出并静置 `0.5s` 才启动新会话；`rp6-gamescope-session` 改为停止（而非启动）`rp6-backlight.service`；`rp6-backlight` 的 `read_actual()` 先确认 `card1-DSI-1/enabled == enabled` 与 `dpms == On` 才读取 `actual_brightness`（避免面板关闭／初始化期间发送 MIPI DSI RX `type=0x37`），并同步纳入 `26-phase5-gamescope-session.sh` 部署。
     - **双向验证结果**：两轮 SSH `Desktop ↔ Gamescope` 往返均通过 — Gamescope 内 `gamescope-wl`、`mangoapp`、`steam`、`steamwebhelper`、Steam CEF（`127.0.0.1:8080`）、Decky（`127.0.0.1:1337`）、`GAMESCOPE_FOCUSED_APP=769`、`RP6 Nintendo Gamepad` 与 `performance` 风扇均就绪，第二轮零下载直接进入；经 `steamos-session-select plasma` 返回 Hyprland 桌面后，`RP6 Desktop`、`fan_mode=balanced`、`package/beta=linux_arm64_stable` 与 `grub.cfg` SHA-256（`248d217e...`）均正常。**部署上述 DSI 修复并手动重启后，用户已真机目视确认可顺利进入独立游戏模式并顺利切回桌面模式**（注：该次检查当下 `rp6` 的 Tailscale SSH `100.82.166.12:22` 超时，尚未重抓重启后 `dmesg`）。注：切换时 `xdg-desktop-portal-gtk.service` 可能因 Gamescope 会话无 `WAYLAND_DISPLAY` 短暂触发 `start-limit-hit`（切回桌面后 `reset-failed` / `start` 即恢复）。
     - **Gamescope `deck-uhid` 手柄与彩色 ABXY／QAM／Select 修复（2027-01-01）**：通过 `rp6-input-mode gamescope` 将游戏模式切至原生 `deck-uhid`（`28de:12f0`）并配合 `rp6-gamescope.yaml`、Armada 内核补丁 `0010`（SM8550 `uhid_char_read` qlock 竞态修复）与 `0011`（`hid-steam` 支持 `0x12f0` + `lizard_mode=0`）、`70-rp6-deck-uhid.rules` 与 `configs/polkit/50-rp6-inputplumber.rules`（同步更新 `pkgbuilds/linux-omarchy-rp6/PKGBUILD` 至 `pkgrel=4`）。免重启热部署 `uhid.ko.zst` 与 `hid-steam.ko.zst`（`7.3.0-omarchy-rp6+`、`lizard_mode=N`、`/dev/hidraw0` `0660 root:input` + `uaccess`）。用户真机确认关闭 Steam 任天堂按键布局后下方提示显示 `A 選擇 B 返回` 且实体红 A／黄 B／蓝 X／绿 Y 一致、Quick Access（`...`）正常打开 QAM，并在 `/dev/hidraw0` 实时抓包确认 `Select` 发送干净的 `SELECT/View`（`byte 9 = 0x10`）无多余键盘事件。修复 `rp6-session-select status` 上报 `input_mode=gamescope`；桌面模式保持 `xbox-elite`。
     - **Gamescope Wi-Fi WCN7850 MAC 解除锁定修复（2027-01-01）**：查明重启后无法连上 Wi-Fi 系因 Steam 的 `UpgradeInterfaceNameBoundActiveConnection` 将 `ricky017-5G.nmconnection` 绑死在 WCN7850 随机开机 MAC（`00:03:7F:12:6C:7B` → 重启变 `00:03:7F:12:77:7C`）。新增 `rp6-wifi-unpin-mac`、`NetworkManager.service.d/rp6-wifi-unpin-mac.conf`、NM dispatcher `10-rp6-wifi-unpin-mac` 与 `22-rp6-wifi-mac.conf`（`wifi.scan-rand-mac-address=no`、`wifi.cloned-mac-address=permanent`、`ipv4.dhcp-timeout=10`），由 `26-phase5-gamescope-session.sh` 部署。真机验证 `wlp1s0` 连上（`192.168.22.15/24`）、`ping 1.1.1.1`（`47.2 ms`）、DNS `steampowered.com`、Steam `Activated/Connected`，`grub.cfg` SHA-256 未变（`248d217e...`）。
     - **Gamescope 性能内嵌界面（`mangohud-rp6 0.8.4-1`）修复（2027-01-02）**：查明原版 `mangohud 0.8.4-1` 下 GPU%、W、VRAM 全为 `0` 的根因（`msm_dpu != msm` 导致 fdinfo／hwmon 匹配失败、未读取 `/sys/class/devfreq/3d00000.gpu`、`drm_memory_type` 留空、电池扫描仅认 `BAT*` 略过 `qcom-battmgr-bat`、SM8550 `power_now` 返回假数值，以及独立 CPU／GPU 功耗无传感器）。新增 `patches/mangohud/0001..0009-*.patch` 与 `pkgbuilds/mangohud-rp6/PKGBUILD`（provides/conflicts `mangohud`）。在 RP6 原生构建并取代原版 `mangohud`，免中断 `gamescope-wl`／`steam`／`Hades2.exe` 热重启 `mangoapp`（PID `27540`）。验证已打开 `Hades2.exe` `fdinfo`、`3d00000.gpu/cur_freq`（`680 MHz`）、`gpuss_1_thermal`（`71°C`）、`drm-engine-gpu`（约 73%）、`drm-resident-memory`（约 3.9 GiB），`grub.cfg` SHA-256 未变（`248d217e...`）、0 个失败服务；**用户已真机确认性能内嵌界面正常显示**。
     - **`mangoapp` CPU 优化（`mangohud-rp6 0.8.4-3`）与风扇降噪调校（2027-01-02）**：新增 `patches/mangohud/0010-mangoapp-avoid-redundant-render-passes.patch`（`pkgrel=3`），修复每帧误跑 3 次 `render()`、缓存 X11 `Atom`、将 `get_atom_info()`（500 ms）与 `GAMESCOPE_FOCUSED_APP_GFX`（250 ms）节流，并将 OpenGL／ImGui HUD 重绘节流至 20 Hz（50 ms）同时保留 `msg_read_thread()` 完整逐帧 frametime 记录；真机（`preset=4` + `Hades2.exe` ~203% CPU）主线程由 `22–24% → 3.5%`，全进程合计由 `~23–26.3% → 5.0%`。游戏模式默认风扇由 `performance` 改为 `balanced`（`rp6-gamescope-session`、`rp6-gaming-mode`），`rp6-fand` 改采最热 3 温区平均 + EMA（0.5）+ 渐进加减速（`+32/-8` PWM/s）+ 较安静曲线，并于主动控管期间安全暂缓 43 个绑定 `pwm-fan` 的 `active` trip 至 `95°C`（备份／还原于 `/run/rp6-fand-trips.json`，所有 `passive`／`hot`／`critical` 保护未动）以防止内核 `step_wise` 抢写回 `pwm1=200`；真机验证 `pwm1` `240 → 132`（稳定 `cdev 5/7`）、RPM `6,357 → 4,262–4,281 RPM`（-33%）、温度稳定（`gpuss-0` `80.4–81.2°C`、`cpuss0` `87.2°C`、`cpu7-top` `91.1°C`、电池 `42.0°C`），`grub.cfg` SHA-256 未变（`248d217e...`）、0 个失败服务，**用户已确认**。
     - **RP6 Power Control Decky 插件与 `rp6-power-mode` CLI（2027-01-02）**：新增 `overlay/usr/local/bin/rp6-power-mode`、`overlay/etc/systemd/system/rp6-power-restore.service`、`decky/rp6-power-control/`（`@decky/api`／`@decky/ui`／`@decky/rollup`）与 `scripts/27-phase5-decky-power-control.sh`，并更新 `rp6-gamescope-session` 在存在 `/var/lib/rp6/power-mode.json` 时调用 `rp6-power-mode restore`。提供四档 SM8550 性能（`eco`：`1459/1785/1843 MHz` + GPU `475 MHz` + `quiet`；`balanced`：`1555/2054/2092 MHz` + GPU `615 MHz` + `balanced`；`performance`：`1785/2323/2476 MHz` + GPU `680 MHz` + `balanced`；`max`：`2016/2803/3187 MHz` + GPU `680 MHz` `performance` + `performance`）、独立风扇覆写（`follow`/`quiet`/`balanced`/`performance`/`auto`）、依 `Router.MainRunningApp` 自动切换每游戏独立档位、实时 CPU／GPU／风扇／电池状态与开机还原。真机验证：`npx tsc --noEmit` + `npm run build`（`dist/index.js` 16 KB）、Decky Loader v4.0.0 加载 `RP6 Power Control (v0.1.0)` 且 `errors=[]`、四档切换／风扇覆写／`status --json` 均通过，`grub.cfg` SHA-256 未变（`248d217e...`）、0 个失败服务，**用户已于 QAM 真机确认**。
   - **仍需现场插线／实测**：USB-C DP Alt Mode 画面输出、DP0 音频，以及 3.5mm 耳机插拔与播放。
