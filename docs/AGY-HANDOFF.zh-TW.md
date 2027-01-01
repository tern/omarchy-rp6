# AGY 交接手冊｜Omarchy 移植至 Retroid Pocket 6

[English](AGY-HANDOFF.md) | **繁體中文** | [简体中文](AGY-HANDOFF.zh-CN.md)

**2026-12-24 · Phase 1、Phase 2 與 Phase 3（3A + 3B）全部實機驗收通過。** RP6 已能透過原廠 UEFI（`VOL−`）由 microSD 非破壞性啟動 `7.3.0-omarchy-rp6+ #5`，開機直接進入完整原生 **Omarchy 4.6.3**（`graphical.target` → `greetd` → `uwsm` → `Hyprland 0.57.2` → `Quickshell`），120Hz 正立橫向顯示、雙喇叭／PipeWire 音訊、Bluetooth 5.4、WCN7850 Wi-Fi 7、GPU 加速、觸控、手把、電源模式與電量皆自動就緒，system／user 失敗服務皆為 **0**。

## 接手位置

- 開發機為 x86_64 Omarchy 主機，工作目錄為本專案根目錄。目標機為 RP6（QCS8550／SM8550，aarch64）。[實機探測紀錄](rp6-live-probe.txt) 來自原有 Armada OS，僅供對照參考。
- 先讀 [AGENTS.md](../AGENTS.md)，執行 `git status -sb` 與 `git diff`。所有開機變更都應保留原廠 UEFI 與 microSD 雙系統流程，禁止寫入內部儲存、`abl_a` 或 `abl_b`。
- 完整路線見[移植規劃書](omarchy-rp6-porting-plan.zh-TW.md)。

## 2026-12-24 實機驗收結果（`7.3.0-omarchy-rp6+ #5`）

| 項目 | 實機狀態 |
|---|---|
| 核心版本 | `7.3.0-omarchy-rp6+ #5` |
| 根檔案系統 (`/`) | `/dev/mmcblk0p2` (`ext4`, `rw,noatime`, `OMARCHY_ROOT`) |
| 開機分割區 (`/boot`) | `/dev/mmcblk0p1` (`vfat`, `OMARCHY_ESP`) |
| 螢幕輸出 | Visionox VTDR6130 1080×1920 120Hz DSC AMOLED 正立橫向（`fbcon=rotate:3`, `TER16x32`），冷／熱重開機直接顯示 `omarchy-rp6 login:`，`actual_brightness=4095`，無條紋破圖 |
| GPU / 韌體 | Adreno A740 + GMU v4.1.9 已載入 |
| 帳號與服務 | `<user>`（`uid=1000`, `wheel`）、`sudo`、`getty@tty1` 運行中、`systemctl --failed` 為 **0** |
| 連線與輸入 | USB-C ECM `usb0`（`172.16.42.1/24`）免密碼 SSH 正常、`wlp1s0` Wi-Fi 7 就緒、手把 `js0` 與 `event0..4` 已偵測 |

## 2026-12-24 Phase 2 實機驗收結果

| 項目 | 實機狀態 |
|---|---|
| Compositor | `Hyprland 0.57.2-27`（Lua 設定）+ `aquamarine 0.16.0`（`backend: drm`, `hardwareCursorsInUse: true`，啟動後核心 0 筆錯誤） |
| 螢幕方向與更新率 | `DSI-1` `1080x1920@120.00Hz`、`scale=1.5`、`transform=1`（正立橫向，邏輯 `1280×720`） |
| GPU 加速 | `freedreno FD740` OpenGL 4.6 Core / OpenGL ES 3.2、`Turnip Adreno (TM) 740` Vulkan 1.4.363（Mesa 26.3.2） |
| 觸控 | `generic ft5x06 (8d)`（FT5452），`input.touchdevice.transform = 1`，四象限點擊切換精準 |
| 手把 | `RetroidPocket Gamepad`（`rsinput`, `0x2020:0x3001`, `ABS_X/Y/RX/RY -1024..1024`, `ABS_Z/RZ 0..1491`, `event1` / `js0`） |
| 網路與時間 | `wlp1s0`（WCN7850 Wi-Fi 7）已連上 5GHz AP（10.5 MiB/s），`systemd-timesyncd` 已同步，Omarchy edge aarch64 + `omarchy-keyring` 已啟用 |

## 2026-12-24 Phase 3（3A + 3B）實機驗收結果

| 項目 | 實機狀態 |
|---|---|
| 桌面與開機流程 | 2026-12-26 已透過 `omarchy-update -y` 升級至 `omarchy-4.6.3-1`（`omarchy-settings-4.6.3-1`、`hyprland 0.57.2-28`、`systemd 263-1`、`uwsm 0.28.0-1`、`linux-firmware-qcom 20261124-1`、`gamescope 3.17.4-1`）+ `Quickshell` + `uwsm` + `greetd`（`graphical.target` 自動登入 `tty1`），重開機後確認 `/boot/EFI/BOOT/grub.cfg` SHA-256 未變動、11 個 RP6 專有韌體皆完好，system／user failed units 皆為 **0**，pending migrations 為 **0**，無 polkit 彈窗 |
| 音訊 | `snd-soc-aw88166`（`/etc/modules-load.d/rp6-audio.conf`）自動綁定 I2C `1-0034` / `1-0035`，`SM8550-RetroidPocket-I2S` + PipeWire / WirePlumber + RTKit 開機自動就緒（雙喇叭 440Hz 實聽通過、耳機與內建麥克風已註冊） |
| 藍牙 5.4 | `rp6-bt-bdaddr.service`（含 25s mgmt index 重試）開機自動設定 `hci0` 為固定本地管理位址 `02:52:50:XX:YY:ZZ`（由 `/sys/devices/soc0/serial_number` 雜湊產生），`Powered: yes`，`bt-agent.service` active |
| 電源、溫控與輸入 | `upower`（`qcom-battmgr-bat` 6000mAh，42%／3.79V／33°C）、`omarchy-power-profiles-daemon`（`performance` / `balanced`）、`pwmfan`（`hwmon47` / `cooling_device4`）、`brightnessctl`（`ae94000.dsi.0` + `htr3212` RGB）、音量／亮度實體鍵 |
| 開機與套件保護 | `/etc/pacman.d/hooks/90-omarchy-boot-splash.hook` 與 `91-omarchy-initcpio-rebuild.hook` 遮蔽至 `/dev/null`、`/etc/mkinitcpio.conf.d/zz-rp6-hooks.conf` 鎖定 `HOOKS` 與 `COMPRESSION="zstd"`、`/etc/polkit-1/rules.d/50-rp6-networkmanager.rules`（保留 `0750 root:polkitd`）、`/boot/EFI/BOOT/grub.cfg` SHA-256 全程未改動 |
| 補齊執行期套件 | `qt6-imageformats`（`.webp` 桌布）、`bluez-tools`（`bt-agent`）、`omarchy-power-profiles-daemon`、`python-gobject`（`screensaver.py`） |

## 已持久化的核心補丁與映像資訊

所有 7 份驗證過的核心補丁已匯出至 `patches/kernel/`，並由 [02-build-kernel.sh](../scripts/02-build-kernel.sh) 在建置時自動冪等套用（`git apply --reverse --check`）：

1. `0001-iommu-arm-smmu-qcom-add-sm8550-mdss-identity-domain.patch` — 加入 `qcom,sm8550-mdss` 至 `qcom_smmu_client_of_match`，避開 `15000000.iommu` `SID=0x1c00` context fault。
2. `0002-clk-qcom-dispcc-sm8550-enable-parent-for-mdp-rcg.patch` — Armada/ROCKNIX `0002`：`disp_cc_mdss_mdp_clk_src` 啟用 `CLK_OPS_PARENT_ENABLE`。
3. `0003-drm-msm-dpu-reset-dsc-cmn-main-cnf-on-disable.patch` — Armada/ROCKNIX `0010` hunk 7：停用 DSC 1.2 時清除 `DSC_CMN_MAIN_CNF`。
4. `0004-drm-msm-dsi-reparent-byte-pixel-src-to-xo-on-disable.patch` — Armada/ROCKNIX `0048`：DSI 關閉時將 byte/pixel 時脈源切回 XO。
5. `0005-drm-msm-dsi-phy-7nm-init-pll-system-muxes-on-enable.patch` — **關鍵修復（Armada `0048b`，修 Linux 7.3 回歸 `cb55f39bf7b1`）**：在 `dsi_7nm_phy_enable()` 設定 `pll->pll_enable_cnt = 1` 時寫入 `REG_DSI_7nm_PHY_PLL_SYSTEM_MUXES = 0xc0` 並 `ndelay(250)`。
6. `0006-drm-panel-vtdr6130-align-rp6-init-with-armada.patch` — 對齊 Armada 的 RP6 Visionox VTDR6130 初始化序列、延遲與 `MIPI_DSI_MODE_LPM`。
7. `0007-arm64-dts-qcom-rp6-add-back-paddle-keys.patch` — 比照 Armada OS，將背面 M1/M2 按鍵註冊為 `gpio-keys`（GPIO 57 `BTN_Z`、GPIO 58 `BTN_C`）。

> `qcs8550-retroidpocket-rp6.dts` 的面板供電（`vdd_disp_1v8` / `vdd_disp_2v8`）維持不加 `regulator-boot-on`，讓 `regulator-fixed` 在 `msm_dpu` 首次啟用前能完整斷電重置面板電源，冷開機即可直接點亮螢幕，無需手動執行 DPMS off→on；現行 `0007` 補丁僅新增背面按鍵 `gpio-keys` 節點。

此外，[kernel-rp6.fragment](../configs/kernel-rp6.fragment) 已將 `CONFIG_DRM_MSM`、`CONFIG_DRM_PANEL_VISIONOX_VTDR6130` 與 `CONFIG_QRTR` / `CONFIG_QCOM_PD_MAPPER` 等完整相依鏈編入核心（`=y`），讓 `msm_dpu` 於 `t=0.717s` 提早綁定，同時維持 `CONFIG_IOMMU_DEFAULT_DMA_STRICT=y`。

| 項目 | 目前基準 |
|---|---|
| 映像 | `build/omarchy-rp6-phase1.img`，16 GiB，權限 600 |
| SHA-256（已同步清理版） | `dcc540e6f19ea2688623f62685554d6a75a2b6bcca57281ea7c3105a0699b86c` |
| 開機 | GPT、512 MiB FAT32 `OMARCHY_ESP`、ext4 `OMARCHY_ROOT`、ARM64 GRUB |
| GRUB 預設參數 | 主選單：`fbcon=rotate:3 fbcon=font:TER16x32`、`console=ttyMSM0,115200n8`、`quiet splash loglevel=3 plymouth.ignore-serial-consoles systemd.show_status=0 rd.systemd.show_status=0 vt.global_cursor_default=0`。面板不是主控台，所以開機文字不出現，Plymouth 顯示 Omarchy logo（2026-12-25 實機確認）。完整日誌仍在 `dmesg` / `journalctl -k`。Safe Debug 保留 `console=tty0`、`earlycon=efifb` 與 `loglevel=7`。 |

## 常用腳本

- [09-usb-ssh-rp6.sh](../scripts/09-usb-ssh-rp6.sh)：透過 NetworkManager 建立持久性 `rp6-usb-debug`（`172.16.42.2/24` ↔ RP6 `172.16.42.1/24`）並連線 SSH。
- [11-finalize-rp6-phase1.sh](../scripts/11-finalize-rp6-phase1.sh)：透過 USB-C SSH 清理 RP6 上的暫時診斷服務與 `rp6debug` hook、更新 GRUB／`/boot/dtbs/qcom/qcs8550-retroidpocket-rp6.dtb`（若 `mkinitcpio.conf` 未變更則跳過 initramfs 重建）並重開機。
- [06-sync-sd-boot.sh](../scripts/06-sync-sd-boot.sh) / [07-rebuild-and-sync-sd.sh](../scripts/07-rebuild-and-sync-sd.sh)：需要離線同步 microSD 時使用。
- [hyprland-rp6.lua](../configs/hyprland-rp6.lua)：Hyprland 0.57+ Lua 設定（注意 Wayland `transform` 為逆時針，正立橫向為 `transform = 1`，不同於 `fbcon=rotate:3`）。
- [12-phase2-bootstrap.sh](../scripts/12-phase2-bootstrap.sh)：同步時間、套用安靜的 Plymouth 開機畫面 GRUB 設定、連線 Wi-Fi 7、設定 Omarchy edge 套件庫並安裝 Hyprland 與測試工具。
- [13-phase2-launch-hyprland.sh](../scripts/13-phase2-launch-hyprland.sh)：透過 `systemd-run`（`PAMName=login`）在 `tty1` 啟動／停止 Hyprland 並抓取 `grim` 截圖。
- [14-phase2-test-input.sh](../scripts/14-phase2-test-input.sh)：透過 `evtest` 驗證手把（`RetroidPocket Gamepad`）或觸控（FT5452）原始事件。
- [15-phase3-audio-bt.sh](../scripts/15-phase3-audio-bt.sh)：載入／持久化 `snd-soc-aw88166`、安裝 PipeWire / WirePlumber / BlueZ / `brightnessctl` 並驗證音效硬體。
- [16-phase3-bt-polish.sh](../scripts/16-phase3-bt-polish.sh)：安裝 `rtkit` / `upower`、部署 `rp6-bt-bdaddr.service` 與音量／亮度實體鍵。
- [17-phase3-omarchy-desktop.sh](../scripts/17-phase3-omarchy-desktop.sh)：遮蔽 Omarchy 開機 hook、安裝 `zz-rp6-hooks.conf` 與 polkit 規則、安裝完整原生 `omarchy` 與執行期套件、初始化 migration baseline、設定 `greetd` + `graphical.target` 並驗證桌面上線。
- [18-phase3-omarchy-polish.sh](../scripts/18-phase3-omarchy-polish.sh)：在實機上補齊與驗證 Phase 3B 保護規則、執行期套件、migration baseline、`graphical.target` 與 `rp6-bt-bdaddr.sh` 重試邏輯（支援 USB-C／Wi-Fi 自動偵測與 `--reboot`）。
- [19-phase4-expand-rootfs.sh](../scripts/19-phase4-expand-rootfs.sh)：在實機線上安全擴充 microSD `OMARCHY_ROOT`（`/dev/mmcblk0p2`）與 `ext4`/`btrfs` 檔案系統至完整容量（嚴格排除內部 UFS `/dev/sd*`，支援 `--dry-run` 與 `--host`）。
- [20-phase4-handheld-ux.sh](../scripts/20-phase4-handheld-ux.sh)：部署 Phase 4B 掌機體驗（`squeekboard`、`inputplumber`、`gtk-layer-shell`、`fcitx5-rime`、`rime-bopomofo`、`wayvnc`、`rp6-osk-toggle` / `rp6-osk-layout` / `rp6-ime-toggle` / `rp6-ime-candidates` / `rp6-keyboard-theme` / `rp6-input-mode` / `rp6-fan-status` / `rp6-screen-off` / `rp6-backlight` / `rp6-mirror`、`rp6-backlight.service`、`rp6-ime-candidates.service`、`rp6-mirror-firewall.service`、`90-rp6-backlight.rules`、`60-rp6-io-scheduler.rules` 搭配 pacman `NoExtract`、`90-rp6-iio.rules`、Hyprland 快捷鍵與外觀、`10-rp6-s2idle.conf` 及 `rp6-s2idle-cpuidle`）。
- [21-phase4-steam-fex.sh](../scripts/21-phase4-steam-fex.sh)：安裝並驗證原生 4 KiB ARM64 Steam + FEX-Emu（搭配 `--with-emulators` 可選裝 RetroArch / PPSSPP）。
- [22-phase4-verify-peripherals.sh](../scripts/22-phase4-verify-peripherals.sh)：檢查與測試 USB-C DP Alt Mode、PipeWire 音訊輸入輸出（`--audio-test`、`--mic-test`）及 `s2idle`（`--diagnose-s2idle`、`--test-s2idle`）。
- [23-mirror-rp6.sh](../scripts/23-mirror-rp6.sh)：透過 USB-C 或 Tailscale 按需啟動 `wayvnc` 螢幕鏡像（Wi-Fi LAN 的 TCP/5900 由 nftables 封鎖）。
- [24-phase4-voice-io.sh](../scripts/24-phase4-voice-io.sh)：部署中文語音讀寫（`voxtype-bin 1.4.0` CPU `SenseVoiceSmall-Q8_0.gguf` + `opencc s2twp`、雙軌 `rp6-tts` `edge-tts >= 7.4.3`／離線 `sherpa-onnx v2.0.4` `matcha-icefall-zh-baker`、48 kHz PipeWire RNNoise 虛擬麥克風來源與 `Start` → `XF86Launch5` Push-to-Talk 綁定）。
- Phase 3B / 4 設定檔：`configs/omarchy-hypr/{monitors,input,looknfeel,autostart,bindings}.lua`、`configs/polkit/{50-rp6-networkmanager,50-rp6-suspend}.rules`、`overlay/etc/greetd/config.toml`、`overlay/etc/mkinitcpio.conf.d/zz-rp6-hooks.conf`、`overlay/etc/nftables.d/rp6-mirror-only.nft`、`overlay/etc/pipewire/pipewire.conf.d/90-rp6-rnnoise.conf`、`overlay/etc/systemd/system/rp6-mirror-firewall.service`、`overlay/etc/systemd/user/{rp6-backlight,rp6-ime-candidates}.service`、`overlay/etc/udev/rules.d/{60-rp6-io-scheduler,90-rp6-backlight,90-rp6-iio}.rules`、`overlay/usr/local/bin/{rp6-screen-off,rp6-backlight,rp6-ime-toggle,rp6-ime-candidates,rp6-keyboard-theme,rp6-osk-layout,rp6-mirror,rp6-tts,rp6-voice-input,rp6-voice-postprocess}`、`overlay/usr/local/share/rp6/{hooks/50-rp6-keyboard,rime/,squeekboard/keyboards/,voxtype/config.toml.template}`、`overlay/usr/local/share/{applications/rp6-screen-off.desktop,applications/rp6-tts.desktop,icons/rp6-screen-off.svg}`、`overlay/usr/local/sbin/rp6-bt-bdaddr.sh`、`overlay/usr/lib/systemd/system-sleep/rp6-s2idle-cpuidle`。

## Phase 4 下一步

1. ~~擴充 `OMARCHY_ROOT` 分割區與檔案系統至 1 TB microSD 完整容量（目前為 16 GiB 映像大小）。~~ **已完成（2026-12-24）**：透過 `19-phase4-expand-rootfs.sh` 線上擴容至 `953.1 GiB`（`df -h /` `938G` 總量、`895G` 可用），`sfdisk --verify` 無錯誤，`/boot/EFI/BOOT/grub.cfg` 未改動。
2. 掌機操作體驗優化：
   - **休眠與喚醒（`s2idle`）— 已在實機驗證通過（2026-12-24）**：定位到 SM8550 在 `s2idle` 下進入 `cpuidle/state1`（`cpu-sleep-*-0` PSCI/RPMh 深睡）會導致卡死或重開；已新增 [rp6-s2idle-cpuidle](../overlay/usr/lib/systemd/system-sleep/rp6-s2idle-cpuidle) 在 `pre`/`post` 休眠期間暫時切換 `state1`，並新增 [50-rp6-suspend.rules](../configs/polkit/50-rp6-suspend.rules) 允許 `wheel` 經 SSH 免密碼執行 `systemctl suspend`。已完成 SSH 休眠與電源鍵喚醒實測（喚醒後 `state1/disable` 自動恢復為 `0`）。
   - **桌面操作 — 已在實機確認（2026-12-28）**：搖桿、面鍵與右搖桿點擊雙向切換桌面／手把皆正常。更新後的 `rp6-desktop.yaml` 將 `M2`（`RightPaddle1`）改綁 `Super+W`（關閉目前視窗）、`X`（`West`）改綁 `Backspace`、`Start` 改綁 `KeyF14`（XKB `XF86Launch5` Push-to-Talk 語音聽寫）。Hyprland 登入時執行 `rp6-input-mode desktop`，開機維持在 **RP6 Desktop**。
   - **背面按鍵 — M1/M2 已於 Desktop 模式綁定**：`patches/kernel/0007-arm64-dts-qcom-rp6-add-back-paddle-keys.patch` 把 M1/M2 做成 gpio-keys（GPIO 57 `BTN_Z`、GPIO 58 `BTN_C`）。執行中的 DTB 已有這兩個節點。Desktop 模式把 M1 對到 `Super+Ctrl+T`、M2（`RightPaddle1`）對到 `Super+W`（關閉視窗，2026-12-28 實機驗證通過）；鍵盤 `SUPER+ALT+W` 仍保留循環切換工作區 1–5。Gamepad 模式保留 M2 為 `RightPaddle1`。
   - **Dock 關閉螢幕（`rp6-screen-off`）— 已部署並通過 DPMS 測試（2026-12-26，`37099bc`；後續更新 `11a5426`、`3f35839`）**：已釘選於 Omarchy Dock，並綁定短按**電源鍵**（`XF86PowerOff`）與 **`SUPER + ALT + O`**；執行期暫時停用觸控、取得 ScreenSaver idle/lock inhibit、透過 `hl.dsp.dpms` 搭配 `set_dpms_with_retry()`（5×150 ms）關閉 `DSI-1`、自動切換 `quiet` 風扇模式（`--fan-mode quiet`），並於按鍵或搖桿喚醒時恢復 `balanced`（`--wake-fan-mode balanced`）且含 `1.5 秒` 防誤觸冷卻（`rp6-screen-off.woke`）。`rp6.launcher` 另會監聽 `~/.config/omarchy/shell.json` 的 `idle.screenOff`（RP6 實機設為 `600` 秒；已用 3 秒觸發實測驗證），而 `configs/omarchy-hypr/looknfeel.lua` 對 `^steam_app_.*` 設定 `idle_inhibit = "focus"`。自動化 DPMS 關／開循環已驗證；實機按鍵／搖桿喚醒手感待確認。
   - **`rp6.launcher` 視窗比例自適應（`c40e6c2`）— 已驗證（2026-12-29）**：依視窗寬高動態縮放卡片尺寸並避免缺少 CJK 字形，解決 `2.0×` 縮放（`960×540`）下的圖示擁擠與文字裁切。
   - **開機速度最佳化 — 已驗證（2026-12-26，`ad0d127`）**：GRUB `timeout=1`（實機 `/boot/EFI/BOOT/grub.cfg` SHA-256 為 `248d217e8d54cf2fdb6b4d2b22fd10cbdd9bca2c5a11b6dcca680220b1fe2478`）、`zstd` initramfs（`zz-rp6-hooks.conf`）、`/boot` `x-systemd.automount`，並將 `rp6-usb-gadget.service` 移出 `Before=network.target sshd.service`。重開機驗證 `graphical.target` 由 `10.4s` 降至 `8.4s`（總開機約 `22.1s → 19.2s`）。
   - **螢幕鍵盤與觸控選字列 — 已在 Firefox 實機驗證（2026-12-26，`37099bc`、`7c98c13`、`795eb94`）**：
     - `rp6-keyboard-theme` + `50-rp6-keyboard` hook 依目前 Omarchy `colors.toml` 與等寬字型自動產生 Squeekboard CSS。
     - 共 12 份版型（預設雙手分欄 `470 + 320 空白間距 + 470` 橫跨 `1280×270`，可透過 `rp6-osk-layout` `F8` 即時切換置中模式；涵蓋英文、大千注音、行列30 的一般與 `terminal/` 版）。動作列使用限定於 Squeekboard 的 `F8`–`F12`（`keymap_idx = 0`），注音與行列按鍵改以 `text:` 輸出，避免 Hyprland + `fcitx5` 快取錯誤的 XKB keymap。
     - `rp6-ime-candidates`（`gtk-layer-shell` Kimpanel `org.kde.impanel`，`rp6-ime-candidates.service`）在螢幕鍵盤正上方停靠觸控選字列（`y=400, h=50`、`KeyboardMode.NONE`），支援直接點擊選字與 `◀`/`▶` 翻頁且不搶焦點。
     - 預設三段循環改為 `keyboard-us` → `rime`（`fcitx5-rime` + `rime-bopomofo` 的 `bopomofo_tw`）→ `array`，注音可即時自動跳出選字列並一鍵上字，同時支援連續打詞。已在 Firefox 實測驗證（`你好`、`妳`、`ㄅㄚˉ`、行列30 `渭`）。
     - 已知限制：`fcitx5` 運作時因 Hyprland `CInputMethodKeyboardGrabV2` 快取 `keymap_idx = 0`，英文模式點擊 `Shift`（`keymap_idx = 1`）仍會輸出小寫。
   - **按需螢幕鏡像（`rp6-mirror`）— 已驗證（2026-12-26，`37099bc`）**：`wayvnc --max-fps=30` 僅綁定 USB-C（`172.16.42.1`）或 `tailscale0`，並以 `rp6-mirror-only.nft` + `rp6-mirror-firewall.service` 封鎖 Wi-Fi LAN 的 TCP/5900；搭配開發機腳本 `scripts/23-mirror-rp6.sh`。
   - **背光亮度持久化（`rp6-backlight.service`）— 已驗證（2026-12-26）**：已 mask 開機早期會回傳 `EINVAL` 的 `systemd-backlight@backlight:ae94000.dsi.0.service`；新增綁定 `graphical-session.target` 的 `rp6-backlight` user 服務與 `90-rp6-backlight.rules`（賦予 `video` 群組寫入權限）。保存／恢復循環已驗證且 `systemctl --failed` 為 **0**；跨重開機亮度恢復待實機確認。
   - **開機日誌清理 — 已驗證（2026-12-26）**：以 `60-rp6-io-scheduler.rules` 搭配 pacman `NoExtract` 取代 `60-omarchy-io-scheduler.rules`，跳過內部 UFS（`*ufshc*`）共享 tagset 的 `EBUSY` 錯誤並保留 `mmcblk0` 使用 `kyber`；新增 `90-rp6-iio.rules`（將 `spmi-adc5-gen3` PMIC ADC 標記為 `ID_INPUT=0`），消除 InputPlumber 30 次重試逾時警告。
   - **省電開機參數評估（2026-12-26）**：目前維持 `configs/grub-rp6.cfg` 中的 `clk_ignore_unused pd_ignore_unused regulator_ignore_unused`（`gcc-sm8550` / `gpu_cc-sm8550` 仍因 `3d6a000.gmu` 維持 `sync_state()` pending，且 `1c00000.pcie`、`wcn7850-pmu`、`3d00000.gpu` 使用 dummy regulator）。
   - **風扇曲線、zram 與 journald — 已驗證（2026-12-26）**：
     - 新增 [rp6-fand](../overlay/usr/local/sbin/rp6-fand)、[rp6-fan-mode](../overlay/usr/local/bin/rp6-fan-mode) 與 [rp6-fand.service](../overlay/etc/systemd/system/rp6-fand.service)，支援 `quiet` / `balanced`（預設）/ `performance` / `auto` 四檔、3°C 遲滯（彙整 `cpuss0..3`、`gpuss-0/1/2/7`、`cpu7-top` 最高溫）、≥85°C 強制高轉速，以及安全釋放（正常切回 `auto` 時對齊 DTS 階梯；異常退出或 ≥70°C 保底 PWM 220）。實機驗證：`performance` `pwm1=50` / `1627 RPM`、`auto`（42.6°C）立即降至 `pwm1=0` / `117 RPM` 減速中、`balanced`（42.2°C）`0 RPM` /（45.7°C）`pwm1=75` / `498 RPM`。
     - 已安裝 `zram-generator 1.2.1-1`（由 `omarchy-settings` 的 `90-omarchy.conf` 提供 `5.6G` `lzo-rle`、`priority=100`、`discard=pages`），並套用 [99-rp6-zram.conf](../overlay/etc/sysctl.d/99-rp6-zram.conf)（`vm.swappiness=180`、`vm.page-cluster=0`）。
     - 已部署 [50-rp6-size.conf](../overlay/etc/systemd/journald.conf.d/50-rp6-size.conf)（`SystemMaxUse=64M`、`RuntimeMaxUse=32M`、`MaxRetentionSec=14day`），日誌容量由 `102M` 縮減至 `61.3M`。
   - **大圖示掌機啟動器與遊戲模式 — 已驗證（2026-12-26）**：
     - 新增 Omarchy 原生外掛 `rp6.launcher`（位於 `overlay/usr/local/share/rp6/plugins/rp6.launcher/`，部署時複製為一般檔案至 `~/.config/omarchy/plugins/rp6.launcher/`），綁定 `SUPER + SHIFT + L`、加入頂部列並釘選於 Dock（`rp6-launcher.desktop`）。通過 `omarchy-plugin-validate` 與 `omarchy-agent-look-plugin`（0 錯誤），並以 `grim` 實機截圖確認排版（`docs/images/rp6-launcher.png`）。
     - 新增 [rp6-gaming-mode](../overlay/usr/local/bin/rp6-gaming-mode)（`steam` Big Picture / `retroarch` / `ppsspp` 全螢幕啟動，自動隱藏 OSK、切 `gamepad` 與 `performance` 風扇並於退出時還原）、[rp6-launcher-toggle](../overlay/usr/local/bin/rp6-launcher-toggle) 與 [rp6-ui-scale](../overlay/usr/local/bin/rp6-ui-scale)（實測 `DSI-1` `1.5×` ↔ `2.0×` 即時切換正常；Agent 視窗對比截圖：`docs/images/rp6-agent-scale-15x.png`、`docs/images/rp6-agent-scale-2x.png`）。
   - **中文語音讀寫（`24-phase4-voice-io.sh`）— 實機驗證通過（2026-12-28）**：
     - 完整調研報告見 [rp6-zh-voice-io-report.html](rp6-zh-voice-io-report.html)；語音輸入錄音 OSD 實機截圖見 `docs/images/rp6-voice-dictation.png`。
     - 已部署 `voxtype-bin 1.4.0-1`（純 CPU `neon-i8mm`，不開 Vulkan；`engine = "gguf"`、`model = "SenseVoiceSmall-Q8_0.gguf"`、`architecture = "sensevoice"`）、`rp6-voice-postprocess`（剝標籤＋單次 `opencc -c s2twp.json`）、`rp6-voice-input`（啟動錄音時自動停止 TTS 並隱藏 Squeekboard）、`rp6-tts`（線上 `edge-tts 7.4.3` `zh-TW-HsiaoChenNeural`／`YunJheNeural` 備援＋離線 `sherpa-onnx v2.0.4` `matcha-icefall-zh-baker`＋`vocos-22khz-univ.onnx`），以及選配 48 kHz PipeWire `rp6_rnnoise_source`（`90-rp6-rnnoise.conf`）。
     - 關鍵修正：InputPlumber `KeyF14`（evdev `184`／`<FK14>` `192`）在預設 XKB `us` keymap 下對應 **`XF86Launch5`**，故 `configs/omarchy-hypr/bindings.lua` 以 `o.bind_hold("XF86Launch5", ...)` 綁定右上方 `Start` Push-to-Talk（另附 `SUPER+SHIFT+V` 切換與 `SUPER+SHIFT+R` 朗讀）。
     - 實機數據：`SenseVoiceSmall-Q8_0.gguf` 載入 `0.19s`、辨識 `6.86s` 音檔耗時 `0.24s`（`RTF=0.073`，含 CLI 啟動 `0.50s`）；`edge-tts 7.4.3` 合成 `6.86s` MP3 耗時 `2.88s`（`41,184 B`）；離線 Matcha 合成 `2.78s` WAV 耗時 `1.31s`（`RTF=0.472`，`122,518 B`）；`rp6-voice-postprocess` 將 `<|zh|><|NEUTRAL|><|Speech|>软件和算法测试` 轉為 `軟體和演算法測試`。實機按鍵測試 `Start`、`M2`、`X` 皆正常，system/user failed units 為 `0/0`，GRUB SHA-256 未變動（`248d217e...`）。
   - **尚未完成**：選配修正 Squeekboard 英文模式在 `fcitx5` 運作時的 `Shift` 大寫輸出，以及實機確認 `rp6-screen-off` 按鍵／搖桿喚醒手感與 `rp6-backlight.service` 跨重開機亮度恢復。
3. 外接擴充與遊戲 — **FEX Turnip Vulkan、模擬器與 Steam 遊戲啟動已驗證；有線周邊待實測**（2026-12-29）：
   - 已安裝：`steam 1.0.0.87-4`、`fex-emu` / `fex-emu-steam 2611.1.r20261207.f6abfc287b-2`、`retroarch 1.22.2-6` 與 `ppsspp 1.20.4-4`。
   - **FEX Turnip Vulkan 已修復（2026-12-26）**：因 Omarchy 的 Aurora `fex-emu` 建置設為 `-DBUILD_THUNKS=OFF`（無 host/guest thunk `.so`），[21-phase4-steam-fex.sh](../scripts/21-phase4-steam-fex.sh) 改透過 [rp6-fex-mesa-setup](../overlay/usr/local/sbin/rp6-fex-mesa-setup)、[rp6-fex-mesa.service](../overlay/etc/systemd/system/rp6-fex-mesa.service) 與 [60-rp6-fex.conf](../overlay/etc/environment.d/60-rp6-fex.conf) 在 `fex-emu-rootfs-arch` 上疊加官方 Arch x86_64/i686 `vulkan-freedreno` + `mesa` + `libdisplay-info` + implicit layers。實測 `FEXBash -c 'vulkaninfo --summary'` 成功識別 `Turnip Adreno (TM) 740`（`turnip Mesa driver`、`Mesa 26.3.1-arch1.3`、API `1.4.363`），且 x86-64 與 i386 雙架構 `libvulkan_freedreno.so` 皆就緒。
   - **內建麥克風已驗證（2026-12-26）**：`22-phase4-verify-peripherals.sh --host rp6 --mic-test` 收音結果為 `MIC_TEST: frames=117760 peak=19143/32767`。
   - **Steam + Proton Experimental (ARM64) 遊戲啟動已驗證（2026-12-29）**：《群侠传：幸存者》（AppID `4957110`，Godot 4.6.1 `gl_compatibility` OpenGL x86_64）已於 `steam -silent` 與 Steam Big Picture 下實測啟動（`SteamLinuxRuntime_4-arm64` + `Proton Experimental (ARM64)` + Freedreno FD740 OpenGL 4.6）。`steamclient64.dll`、`gameoverlayrenderer64.dll`、`libqx_native`、雲端存檔與 PipeWire 48 kHz 音訊皆運作正常；首次 138 個 shader 暖機（約 10–15 秒灰畫面＋20–35 秒編譯）完成後，後續由 Big Picture 啟動約 7 秒即可穩定 60 FPS（`low1_ms: 16.8`）進入開場動畫。已於 `04-build-sd-image.sh`、`21-phase4-steam-fex.sh` 與 RP6 實機補齊 `en_US.UTF-8` locale 以消除 `pv-locale-gen` 延遲（`SteamLinuxRuntime_4-arm64/_v2-entry-point -- /usr/bin/true` 實測 `0.695s`、0 警告），並更新 `configs/omarchy-hypr/looknfeel.lua` 匹配 `^Steam Big Picture (Mode|模式)$`，加上 `tile = true` 與 `window.active` 自動拉回全螢幕（修正退出遊戲後掉成畫面外浮動視窗的問題；註：實機 `~/.config/hypr/looknfeel.lua` 另有 `cursor.no_hardware_cursors = true`，重跑 `21-phase4-steam-fex.sh` 會整檔覆蓋）。另已透過 `omarchy language zh-TW` 切換實機 Omarchy 介面為繁體中文，並在 `18-phase3-omarchy-polish.sh` 補上 `omarchy-language seed zh-TW`。
   - **Decky Loader `v4.0.0` ARM64 與 `RP6 Agent Doctor` 已驗證（2026-12-29）**：透過 [25-phase4-decky-agent-doctor.sh](../scripts/25-phase4-decky-agent-doctor.sh) 部署（`/home/tern/homebrew/services/PluginLoader`、`plugin_loader.service`、`~/.local/share/Steam/.cef-enable-remote-debugging`；獨立倉庫位於 [tern/decky-agent-doctor](https://github.com/tern/decky-agent-doctor)）。實機於 AppID `4957110` 注入 `WINEDLLOVERRIDES=opengl32=d`（重現 `Unable to initialize video driver` 彈窗）測試：`RP6 Agent Doctor` 收集 Proton／Steam／引擎／系統診斷資料，`codex` 約 18 秒診斷出根因，套用其建議的啟動選項修復後恢復 Freedreno FD740 OpenGL 4.6 正常開機（`grok` 在完整診斷包上 120 秒逾時；`agy` 需互動式登入；`steam_env.py` 會自動建立並 `chown` `PROTON_LOG_DIR`，且收集映射中的 Hyprland 視窗標題）。
   - **24 / 24 Steam 遊戲啟動驗證通過（2026-12-31，`639055b`、`59a4921`）**：於 [60-rp6-fex.conf](../overlay/etc/environment.d/60-rp6-fex.conf) 補上 `STEAM_COMPAT_GRAPHICS_PROVIDER`（修復 5 款 FEX x86-64 Linux 遊戲），並於 [21-phase4-steam-fex.sh](../scripts/21-phase4-steam-fex.sh) 補建 `~/.steam/sdk{64,32}` symlinks（修復 *Astral Ascent* `1280930`）。透過 `RP6 Agent Doctor`（`codex`）診斷並修復 *Into the Breach*（`590380` → `SteamLinuxRuntime_sniper`）與 *Hades II*（`1145350` → `VKD3D_FEATURE_LEVEL=12_1 %command%`）。完整名單見 [tested-games.zh-TW.md](tested-games.zh-TW.md)。
   - **核心 `drm/msm` GPU 復原死鎖已根治（`7.3.0-omarchy-rp6+ #6`，2026-12-31）**：查明 `2026-12-31 00:02` `gpu-worker:144` 與 `irq/23-arm-smmu:145` 在 `gpu->lock`／`fault_coredump_done` 上的 AB-BA 死鎖。新增補丁 [0008](../patches/kernel/0008-drm-msm-avoid-fault-coredump-deadlock-during-recovery.patch)（`gpu->recovering` 旗標＋`adreno_fault_handler` 改用 `mutex_trylock(&gpu->lock)`）與 [0009](../patches/kernel/0009-drm-msm-free-crash-state-asynchronously.patch)（`msm_gpu_crashstate_free_worker` 延後至 `system_dfl_wq` 非同步釋放），更新 `pkgbuilds/linux-omarchy-rp6/PKGBUILD` 至 `pkgrel=3`，部署至 RP6（舊開機檔備份於 `/var/backups/rp6-kernel-prev/`）並實機開機驗證進入 `#6`（`/proc/kallsyms` 已確認修補符號、`0/0` failed units、`grub.cfg` SHA-256 未變動 `248d217e...`）。
   - **Phase 5 獨立 Gamescope 遊戲模式會話 — 已實機驗證通過（2027-01-01）**：新增 [26-phase5-gamescope-session.sh](../scripts/26-phase5-gamescope-session.sh)、`overlay/etc/greetd/config-gamescope.toml`、`overlay/etc/sudoers.d/50-rp6-session-restart`、`overlay/usr/local/sbin/rp6-session-restart`、`overlay/usr/local/bin/{rp6-session-launcher,rp6-gamescope-session,rp6-session-select,steamos-session-select}` 與 `overlay/usr/local/share/applications/rp6-gamescope-mode.desktop`，並更新 `rp6.launcher` 顯示「獨立遊戲模式」入口（預設開機維持 `desktop`，可透過 `rp6-session-select set-default gamescope` 變更）。
     - **實機關鍵細節**：stock `gamescope 3.17.4-1` 在 RP6 無 EDID `DSI-1` 上可直接以 `--backend drm --prefer-output '*,DSI-1' --force-orientation left -W 1920 -H 1080 -r 120` 啟動（不需 `--force-composition-rotation`，Turnip Adreno 740 + `generic ft5x06 (8d)` 觸控綁定正常）。其行程 `comm` 為 `gamescope-wl`。`rp6-session-restart` 直接停止並啟動 `greetd.service`（避免先 `uwsm stop` 觸發 `agreety` 30 秒逾時）。`-steamos3` 會把 `package/beta` 改寫為過時的 `steamdeck_stable`（`1792618285`），因此 `rp6-gamescope-session` 顯式傳入 `-clientbeta linux_arm64_stable`（`1797911173`）並於結束時透過 `sync_steam_beta_channel()` 寫回 `package/beta`。
     - **MIPI DSI 黑畫面競態修正**：首次實機手動切換時曾遇有音效但黑畫面（`dsi_cmds2buf_tx ret=-110`、`failed to enable backlight: -110`、`enc35 frame done timeout`）。已修正三處：`rp6-session-restart` 停止 `greetd` 後等待最多 8 秒至 `Hyprland`/`gamescope-wl`/`gamescope` 完全退出並靜置 `0.5s` 才啟動新會話；`rp6-gamescope-session` 改為停止（而非啟動）`rp6-backlight.service`；`rp6-backlight` 的 `read_actual()` 先確認 `card1-DSI-1/enabled == enabled` 與 `dpms == On` 才讀取 `actual_brightness`（避開面板關閉／初始化期間送出 MIPI DSI RX `type=0x37`），並同步納入 `26-phase5-gamescope-session.sh` 部署。
     - **雙向驗證結果**：兩輪 SSH `Desktop ↔ Gamescope` 往返皆通過 — Gamescope 內 `gamescope-wl`、`mangoapp`、`steam`、`steamwebhelper`、Steam CEF（`127.0.0.1:8080`）、Decky（`127.0.0.1:1337`）、`GAMESCOPE_FOCUSED_APP=769`、`RP6 Nintendo Gamepad` 與 `performance` 風扇皆就緒，第二輪零下載直接進入；經 `steamos-session-select plasma` 返回 Hyprland 桌面後，`RP6 Desktop`、`fan_mode=balanced`、`package/beta=linux_arm64_stable` 與 `grub.cfg` SHA-256（`248d217e...`）皆正常。**部署上述 DSI 修正並手動重開機後，使用者已實機肉眼確認可順利進入獨立遊戲模式並順利切回桌面模式**（註：該次檢查當下 `rp6` 的 Tailscale SSH `100.82.166.12:22` 逾時，尚未重抓重開機後 `dmesg`）。註：切換時 `xdg-desktop-portal-gtk.service` 可能因 Gamescope 會話無 `WAYLAND_DISPLAY` 短暫觸發 `start-limit-hit`（切回桌面後 `reset-failed` / `start` 即恢復）。
     - **Gamescope `deck-uhid` 手把與彩色 ABXY／QAM／Select 修正（2027-01-01）**：透過 `rp6-input-mode gamescope` 將遊戲模式切至原生 `deck-uhid`（`28de:12f0`）並搭配 `rp6-gamescope.yaml`、Armada 核心補丁 `0010`（SM8550 `uhid_char_read` qlock 競態修正）與 `0011`（`hid-steam` 支援 `0x12f0` + `lizard_mode=0`）、`70-rp6-deck-uhid.rules` 與 `configs/polkit/50-rp6-inputplumber.rules`（同步更新 `pkgbuilds/linux-omarchy-rp6/PKGBUILD` 至 `pkgrel=4`）。免重開機熱部署 `uhid.ko.zst` 與 `hid-steam.ko.zst`（`7.3.0-omarchy-rp6+`、`lizard_mode=N`、`/dev/hidraw0` `0660 root:input` + `uaccess`）。使用者實機確認關閉 Steam 任天堂按鍵配置後下方提示顯示 `A 選擇 B 返回` 且實體紅 A／黃 B／藍 X／綠 Y 一致、Quick Access（`...`）正常開啟 QAM，並於 `/dev/hidraw0` 即時擷取確認 `Select` 送出乾淨的 `SELECT/View`（`byte 9 = 0x10`）無多餘鍵盤事件。修正 `rp6-session-select status` 回報 `input_mode=gamescope`；桌面模式維持 `xbox-elite`。
     - **Gamescope Wi-Fi WCN7850 MAC 解除鎖定修正（2027-01-01）**：查明重開機後無法連上 Wi-Fi 係因 Steam 的 `UpgradeInterfaceNameBoundActiveConnection` 將 `ricky017-5G.nmconnection` 綁死在 WCN7850 隨機開機 MAC（`00:03:7F:12:6C:7B` → 重開機變 `00:03:7F:12:77:7C`）。新增 `rp6-wifi-unpin-mac`、`NetworkManager.service.d/rp6-wifi-unpin-mac.conf`、NM dispatcher `10-rp6-wifi-unpin-mac` 與 `22-rp6-wifi-mac.conf`（`wifi.scan-rand-mac-address=no`、`wifi.cloned-mac-address=permanent`、`ipv4.dhcp-timeout=10`），由 `26-phase5-gamescope-session.sh` 部署。實機驗證 `wlp1s0` 連上（`192.168.22.15/24`）、`ping 1.1.1.1`（`47.2 ms`）、DNS `steampowered.com`、Steam `Activated/Connected`，`grub.cfg` SHA-256 未變（`248d217e...`）。
     - **Gamescope 效能內嵌介面（`mangohud-rp6 0.8.4-1`）修正（2027-01-02）**：查明原版 `mangohud 0.8.4-1` 下 GPU%、W、VRAM 全為 `0` 的根因（`msm_dpu != msm` 導致 fdinfo／hwmon 匹配失敗、未讀取 `/sys/class/devfreq/3d00000.gpu`、`drm_memory_type` 留空、電池掃描僅認 `BAT*` 略過 `qcom-battmgr-bat`、SM8550 `power_now` 回傳假數值，以及獨立 CPU／GPU 瓦數無感測器）。新增 `patches/mangohud/0001..0009-*.patch` 與 `pkgbuilds/mangohud-rp6/PKGBUILD`（provides/conflicts `mangohud`）。於 RP6 原生建置並取代原版 `mangohud`，免中斷 `gamescope-wl`／`steam`／`Hades2.exe` 熱重啟 `mangoapp`（PID `27540`）。驗證已開啟 `Hades2.exe` `fdinfo`、`3d00000.gpu/cur_freq`（`680 MHz`）、`gpuss_1_thermal`（`71°C`）、`drm-engine-gpu`（約 73%）、`drm-resident-memory`（約 3.9 GiB），`grub.cfg` SHA-256 未變（`248d217e...`）、0 個失敗服務；**使用者已實機確認效能內嵌介面正常顯示**。
     - **`mangoapp` CPU 最佳化（`mangohud-rp6 0.8.4-3`）與風扇降噪調校（2027-01-02）**：新增 `patches/mangohud/0010-mangoapp-avoid-redundant-render-passes.patch`（`pkgrel=3`），修正每幀誤跑 3 次 `render()`、快取 X11 `Atom`、將 `get_atom_info()`（500 ms）與 `GAMESCOPE_FOCUSED_APP_GFX`（250 ms）節流，並將 OpenGL／ImGui HUD 重繪節流至 20 Hz（50 ms）同時保留 `msg_read_thread()` 完整逐幀 frametime 記錄；實機（`preset=4` + `Hades2.exe` ~203% CPU）主執行緒由 `22–24% → 3.5%`，全行程合計由 `~23–26.3% → 5.0%`。遊戲模式預設風扇由 `performance` 改為 `balanced`（`rp6-gamescope-session`、`rp6-gaming-mode`），`rp6-fand` 改採最熱 3 溫區平均 + EMA（0.5）+ 漸進加減速（`+32/-8` PWM/s）+ 較安靜曲線，並於主動控管期間安全暫緩 43 個綁定 `pwm-fan` 的 `active` trip 至 `95°C`（備份／還原於 `/run/rp6-fand-trips.json`，所有 `passive`／`hot`／`critical` 保護未動）以防止核心 `step_wise` 搶寫回 `pwm1=200`；實機驗證 `pwm1` `240 → 132`（穩定 `cdev 5/7`）、RPM `6,357 → 4,262–4,281 RPM`（-33%）、溫度穩定（`gpuss-0` `80.4–81.2°C`、`cpuss0` `87.2°C`、`cpu7-top` `91.1°C`、電池 `42.0°C`），`grub.cfg` SHA-256 未變（`248d217e...`）、0 個失敗服務，**使用者已確認**。
   - **仍需現場插線／實測**：USB-C DP Alt Mode 畫面輸出、DP0 音訊，以及 3.5mm 耳機插拔與播放。
