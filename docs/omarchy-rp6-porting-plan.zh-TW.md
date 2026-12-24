# Omarchy × Retroid Pocket 6 (QCS8550) 原生移植規劃書

[English](omarchy-rp6-porting-plan.md) | **繁體中文** | [简体中文](omarchy-rp6-porting-plan.zh-CN.md)

*Technical Blueprint · Native Arch Linux / Hyprland Handheld Port*

基於 `RetroidPocket/linux`（`retroidpocket/v7.3`）與官方 Omarchy aarch64（`edge`）套件庫，以**無損原廠 UEFI（`VOL−`）+ microSD 雙系統**為優先路線，打造非 proot / chroot 的原生 Omarchy 掌機系統。

| 欄位 | 數值 |
|---|---|
| 裝置 | Retroid Pocket 6 (RP6) |
| Target SoC | QCS8550 / SM8550 |
| GPU / Vulkan | Adreno 740 (Turnip) |
| Display Panel | VTDR6130 1080×1920@120 |
| Memory Page | 4KB Native (有利 FEX) |
| Kernel | Linux 7.3 (Mainline) |
| Current OS (SD) | Armada OS (已可開機) |
| Boot Mode | Stock UEFI + GRUB + DTB |
| Repo | `tern/omarchy-rp6` |
| 更新日期 | 2026-12-21 |

## 0. 實機探測與前置環境狀態

> [!TIP]
> **重大利多：RP6 已成功在 microSD 上跑起 Armada OS**
>
> 這代表 RP6 的開機鏈（UEFI / OpenABL）、microSD 讀寫、螢幕點亮與專有 firmware 組合都已經在你的實機上驗證成功。我們可以直接從目前運作中的 Armada OS 系統內讀取並備份 `/usr/lib/firmware/qcom/...`、`aw883xx_acf.bin`、開機參數與 `dmesg` 基線，**無須再自行解包 Android OTA 或 root 裝置**！

> [!TIP]
> **Live RP6 Probe 完成（Armada OS 20261109.dfed5d6 / Linux 7.2.6）**
>
> 已透過 `./scripts/00-probe-rp6.sh` 完成唯讀探測（完整快照：[docs/rp6-live-probe.txt](rp6-live-probe.txt)），並以 `./scripts/01-extract-firmware.sh --from-ssh rp6` 提取並驗證全部必要韌體（`SHA256SUMS` 全數通過，排除於 git 之外）。
>
> - **UEFI 狀態：**確認存在 `/sys/firmware/efi`（含 `efivars` 與 `esrt`）。
> - **microSD 配置：**`mmcblk0`（953.6G）分為 `p1` 501M vfat (`ARMADA`, `/boot/efi`)、`p2` 1G ext4 (`/boot`)、`p3` 952.1G btrfs (`/`)。
> - **實機驗證 cmdline：**已同步加入 `allow_mismatched_32bit_el0 fw_devlink.strict=1 pcie_ports=compat psi=1 cpufreq.default_governor=schedutil swiotlb=8192` 至 `configs/grub-rp6.cfg`。
> - **已提取韌體（`firmware-staging/`）：**`adsp.mbn` (28M)、`adsp_dtb.mbn` (16K)、`aw883xx_acf.bin` (84K)、`adspr.jsn` / `adsps.jsn` / `adspua.jsn` / `battmgr.jsn`、`cdsp.mbn` (6.8M, 自 `ayn/`)、`cdsp_dtb.mbn` (8K, 自 `ayn/`)、`a740_zap.mbn` (12K, 自 `.xz` 解壓)。
> - **實機載入額外模組：**已補入 `CONFIG_ATH12K_WIFI7=m`、`CONFIG_VIDEO_QCOM_IRIS=m`、`CONFIG_INPUT_QCOM_SPMI_HAPTICS=m`（`qcom_hv_haptics`，供 `rsinput` 震動）至 `configs/kernel-rp6.fragment`。
> - **顯示 / 電源 / 休眠：**`card1-DSI-1` 原生 `1080x1920`（雙模式）、`card1-DP-1`、`renderD128`、`[s2idle] deep`；`inputplumber.service` 運作中。

| 開發機檢查項目 | 狀態 | 說明 / 待處理事項 |
|---|---|---|
| Host 環境 | OK | Omarchy x86_64 主機（`7.3.8-1-omarchy`）· 建議保留 ≥30 GB 可用空間 |
| Cross Compiler / QEMU | 注意 | `aarch64-linux-gnu-gcc`（Arm GNU Toolchain 14.2.1）；`qemu-aarch64` binfmt 已啟用 |
| 映像與音訊編譯工具 | OK | `cmake`、`alsatplg`、`m4`、`dtc`、`pahole`、`flex`、`bison`、`openssl`、`parted`、`mkfs.vfat`、`mkfs.ext4`、`mkfs.btrfs`、`bsdtar` |
| 缺少套件 | 待安裝 | `sudo pacman -S --needed bc arch-install-scripts`（核心編譯與 `pacstrap`/`arch-chroot` 必備） |
| GitHub CLI | OK | 選配；已授權 `repo` 權限以供發布 |

## 1. 整體架構與技術路線建議

### 開源方案對比與取捨

| 參考專案 | 解決場景 | 核心技術棧 | 與當前需求差異 | 採納 / 排除理由 |
|---|---|---|---|---|
| **ROCKNIX** (`SM8550`) | 模擬器掌機（EmulationStation） | Buildroot 唯讀 SquashFS + OpenABL | 非 Arch、非完整桌面發行版 | **參考**：硬體啟用與 OpenABL；**排除**：唯讀 SquashFS 基底 |
| **Armada OS** (`armada-os/armada`) | 類 SteamOS ARM 掌機（Steam + FEX + KDE） | Fedora `bootc` + ROCKNIX kernel/OpenABL + `dtbloader` + `inputplumber` | Fedora 不可變系統，非 Arch / Hyprland | **高度參考**：`dtbloader`、`inputplumber`、FEX/Turnip、現成 RP6 firmware 來源 |
| **Omarchy aarch64** (`omacom/omarchy*`) | Snapdragon X 筆電原生 Arch + Hyprland | Omarchy 自建 ALARM mirror + `[omarchy]` repo + `linux-omarchy-aarch64` (`7.3.8`) | 預設面向筆電（Windows firmware 提取、多機種 UKI/Limine） | **直接採納**：作為 userspace、套件庫與 Kconfig 基底 |
| **Omarchy Pocket** (`pocket-nexus/omarchy-pocket`) | 輕量掌機外殼（`proot` / PocketJS） | Android 上層容器 + PocketJS shell | 非原生 Linux、非真實 Hyprland | **排除**：容器架構（僅可參考小螢幕排版思路） |

```mermaid
flowchart LR
    UEFI["STOCK / OPENABL — RP6 UEFI (VOL-): 零改動內部 abl 分區"]
    GRUB["ESP FAT32 (p1, 512M) — GRUB AA64 + DTB: 顯式載入 rp6.dtb 防黑屏"]
    KERNEL["KERNEL + INITRAMFS — linux-omarchy-rp6 7.3: VTDR6130, RSInput, MSM"]
    ROOTFS["ROOTFS (p2, ext4 / Btrfs) — Omarchy aarch64 + Hyprland: Turnip, AudioReach, InputPlumber"]
    FW["FW LAYER (/usr/lib/firmware/qcom/sm8550/retroidpocket/): adsp.mbn, adsp_dtb.mbn, cdsp.mbn, cdsp_dtb.mbn, a740_zap.mbn, aw883xx_acf.bin, SM8550-RetroidPocket-I2S-tplg.bin"]

    UEFI --> GRUB --> KERNEL --> ROOTFS
    FW -.-> KERNEL
    FW -.-> ROOTFS
```

### 1.1 推薦基底方式：乾淨 `pacstrap` + Omarchy aarch64 鏡像 + 本地 `[platform]` Repo

- **排除直接拆改 `omarchy-snapdragon.iso`**：ISO 安裝精靈綁定筆電磁碟加密/Limine/systemd-boot 與 Windows firmware 提取邏輯，改裝成本高且難追蹤上游。
- **採納乾淨 `pacstrap` + `configs/pacman-rp6-edge.conf`**：直接對齊 `omacom/omarchy-iso` 官方的 `configs/pacman-online-aarch64-edge.conf`：
  - `[platform]`（最高優先權，放 `linux-omarchy-rp6`、`rp6-audio-config`、`rp6-firmware`）
  - `[omarchy]` → `https://pkgs.omarchy.org/edge/$arch`
  - `[core]` / `[extra]` / `[alarm]` / `[aur]` → `https://arm-mirror.omarchy.org/$arch/$repo`
- 務必使用 Omarchy 官方同步鏡像，避開上游 Arch Linux ARM 與 `hyprland` / `aquamarine` ABI 不同步。

### 1.2 Kernel 策略：兩階段推進（同為 Linux 7.3 基底）

核實結果顯示 **`omacom/omarchy-pkgs` 的 `linux-omarchy-aarch64`（`7.3.8`）與 `RetroidPocket/linux`（`retroidpocket/v7.3`，基底 `c03c1a14`）同處 Linux 7.3 系列**，且 RP6 專屬改動非常集中（約 12 個 commit）。

1. **Phase 1–3（Bring-up 期）**：直接編譯 `RetroidPocket/linux`（`retroidpocket/v7.3`），並以 `linux-omarchy-aarch64` 的 `config.aarch64` 為底，疊加 `configs/kernel-rp6.fragment`（不要用裸 mainline `defconfig`，它缺 Btrfs、zram、cgroup v2、nftables、overlayfs）。打包為 `linux-omarchy-rp6` 並宣告 `provides=('linux-omarchy')`。
2. **Phase 4+（長期維護期）**：將 RP6 的 ~12 個關鍵 commit（DTS、`rsinput`、`panel-visionox-vtdr6130`、`leds-htr3212`、2 個 DPU command-mode patch、3 個音訊/SoundWire patch）以 patch series 形式 rebase 進 `linux-omarchy-aarch64`，即可同時享有 Omarchy 的 **BORE 排程器、ADIOS I/O 排程器**與 `ath12k`/`drm/msm` 修正。

### 1.3 Boot 方式比較

| 方案 | 原理 | 優點 | 缺點 / 風險 | 建議定位 |
|---|---|---|---|---|
| **A. 原廠 UEFI (`VOL−`) + GRUB** | SD 卡 FAT32 ESP 放 `EFI/BOOT/BOOTAA64.EFI`，由 `grub.cfg` 顯式執行 `devicetree` | **零碰內部 `abl_a`/`abl_b`**，拔卡即回 Android，無變磚風險 | 開機進 Linux 需按住 `VOL−` 選 UEFI | **Phase 1–3 首選** |
| **B. OpenABL / ROCKNIX ABL + `dtbloader`** | 刷入客製 OpenABL 至 `abl_a`/`abl_b`（目前部分 Armada 安裝方式使用） | 可設預設啟動 Linux、支援 UEFI 變數（需 QSEECOM patch） | RP6 **無公開 QFIL/EDL 救磚包**，刷壞風險極高 | **Phase 4 選配**（若已裝則可直接沿用） |
| **C. `fastboot boot`** | USB 傳送臨時 `boot.img`（`Image.gz` + DTB 串接） | 快速驗證新編核心，免拔插 SD 卡 | 僅單次開機生效，需解鎖 bootloader | **開發除錯輔助** |

> 備註：實際 probe RP6（Armada OS）後即可確認目前這台裝置是走 Stock UEFI（`EFI/BOOT/BOOTAA64.EFI`）還是已刷 OpenABL，屆時 `grub-rp6.cfg` 與 SD 卡分割可完全相容沿用。

## 2. 分階段實作步驟

### Phase 1：最小可行版本（microSD 開機進入 Shell）— *MVP · 當前目標*

1. 從現有 Armada OS（`ssh rp6`）透過 `./scripts/01-extract-firmware.sh --from-ssh rp6` 提取 RP6 專有 firmware 至 `firmware-staging/`。
2. 執行 `./scripts/02-build-kernel.sh` 交叉編譯 `Image`、modules 與 `qcom/qcs8550-retroidpocket-rp6.dtb`（先確認 host 已安裝 `bc`）。
3. 執行 `./scripts/03-build-audio.sh`（可立即於本機驗證）編譯 `SM8550-RetroidPocket-I2S-tplg.bin` 與整理 3 個 UCM2 檔案。
4. 執行 `./scripts/04-build-sd-image.sh` 產出 GPT microSD 映像：`p1` 為 512MiB FAT32（`OMARCHY_ESP`），`p2` 為 ext4（或 `--fs btrfs`，`OMARCHY_ROOT`）。
5. 預設啟用 `rp6-usb-gadget.service`（USB-C ECM `172.16.42.1/24`）與 Safe Debug GRUB 條目（`modprobe.blacklist=msm`），即使黑畫面也能透過 USB SSH 抓 `dmesg`。

**驗收標準：**開機進入 `login:`（或 USB SSH 可登入），`uname -a` 為 `7.3.x-rp6`，`lsblk` 可同時看到 `mmcblk0` 與內部 UFS（`sda..sdf`）。

### Phase 2：基本桌面（Hyprland）與輸入可用 — *Graphics & Input*

- 安裝 `mesa`、`vulkan-freedreno`、`hyprland`、`aquamarine`、`xdg-desktop-portal-hyprland`、終端機與 `wvkbd`（虛擬鍵盤）。
- 確認 `/dev/dri/card0`（`msm`）與 `renderD128` 出現，`dmesg | grep -iE "adreno|zap|msm"` 無缺少 `a740_zap.mbn` / `a740_sqe.fw` / `gmu_gen70200.bin`。
- 套用 `configs/hyprland-rp6.conf` 處理 Visionox VTDR6130 面板旋轉（原生 1080×1920，DTS 已標 `rotation = <270>`，避免 DRM + Hyprland 雙重旋轉）與 FocalTech `ft5452` 觸控座標對齊。
- 以 `evtest` 驗證 `RetroidPocket Gamepad`（`uart15`，VID `0x2020` / PID `0x3001`，`axis-range = 1024`）。

**驗收標準：**`hyprctl monitors` 顯示 `DSI-1` 橫向 `1920x1080@120Hz`，`vulkaninfo` 辨識為 Adreno 740 / Turnip，觸控精準。

### Phase 3：音訊、Wi-Fi/藍牙、電源管理、風扇與手柄完整可用 — *Full Hardware*

- **音訊**：整合 `rp6-audio-config`（`SM8550-RetroidPocket-I2S-tplg.bin` + UCM2）與 `aw883xx_acf.bin`，啟動 PipeWire/WirePlumber，確認內建雙喇叭、3.5mm 耳機、麥克風與 USB-C DP 音訊自動切換。
- **Wi-Fi / BT**：`ath12k_pci`（`17cb:1107`，WCN7850 hw2.0）+ `hci_uart`/`btqca`（`uart14`）。
- **溫控風扇**：檢查 DTS 內建 `pwm_fan` 與 50°C–80°C active thermal trips（`/sys/class/hwmon/` 與 `cooling_device*`）。
- **電源 / DP / RGB**：`pmic-glink`（`qcom-battmgr-bat`）、USB-C PD 角色切換與 DP Alt Mode、`leds-htr3212`（`/sys/class/leds/l:*`, `r:*`）、`systemctl suspend`（`s2idle`）喚醒測試。
- **手柄桌面映射**：部署 `inputplumber`（與 Armada/SteamOS 同源），一鍵切換「Gamepad 模式 ↔ 桌面滑鼠鍵盤模式」。

### Phase 4：Omarchy 套件與體驗整合 — *Omarchy Integration*

- 對齊 `omacom/omarchy` 套件清單：`omarchy-base.packages` + `omarchy-aarch64.packages`（`zram-generator`、`pipewire-jack`、`gst-plugin-pipewire`）+ Qualcomm 相關（取 `linux-firmware-qcom`、`vulkan-freedreno`，**排除** Windows 專用的 `qcom-firmware-extract` 與筆電 UKI 用的 `systemd-stub-omarchy`）。
- 掌機調校皆放使用者覆寫層（`~/.config/hypr/`），不破壞 `omarchy update`：`DSI-1` 建議縮放 `1.5`（邏輯 1280×720），外接螢幕自動切換 `1.0`。
- `/etc/pacman.conf` 維持 `[platform]` 置頂，並以 `linux-omarchy-rp6` 的 `provides`/`conflicts`（或 `IgnorePkg`）保護 RP6 核心不被筆電版覆蓋。
- 導入 Btrfs + Snapper 快照回滾，降低實驗性更新風險。

### Phase 5（可選）：Steam / FEX / Gamescope 遊戲模式 — *Optional Gaming*

- RP6 QCS8550 為原生 **4KB 分頁**，比 Apple Silicon（16KB，需 `aurora-userpages` / `muvm`）更單純，可直接參考 Armada OS 採用原生 `fex-emu` + x86_64/x86 RootFS + Thunking（轉發至宿主 `vulkan-freedreno` / Turnip）跑 Steam + Proton。
- 可建立獨立 `gamescope-session` 與 Omarchy Hyprland 桌面雙模式切換。
- 不直接安裝 `omacom/omarchy-pkgs` 的 `omarchy-steam-fex`（該套件硬依賴 Apple Silicon 專屬套件）。

## 3. 關鍵技術細節與注意事項

### 3.1 Device Tree 與硬體識別

- 主要檔案：`arch/arm64/boot/dts/qcom/qcs8550-retroidpocket-rp6.dts` 與 `qcs8550-retroidpocket-common.dtsi`。
- 識別屬性：`compatible = "retroidpocket,rp6", "qcom,qcs8550", "qcom,sm8550";`、`qcom,msm-id = <603 0x20000>;`、`qcom,board-id = <0x1001f 0>;`。
- 原廠 UEFI 只會傳入極簡 DTB，缺面板/電源/音訊/手柄節點；**GRUB 必須顯式指定 `devicetree /dtbs/qcom/qcs8550-retroidpocket-rp6.dtb`**（若改 `systemd-boot` 則須 chainload `dtbloader`）。

### 3.2 Qualcomm 專有 Firmware 完整清單

| 子系統 / 用途 | 目標路徑（`/usr/lib/firmware/` 下） | 來源 |
|---|---|---|
| ADSP（音訊、`pmic-glink` 電量、PD/DP、感測器） | `qcom/sm8550/retroidpocket/rp6/adsp.mbn`<br>`qcom/sm8550/retroidpocket/rp6/adsp_dtb.mbn` | RP6 Armada OS / Android vendor |
| CDSP（計算 DSP） | `qcom/sm8550/retroidpocket/cdsp.mbn`<br>`qcom/sm8550/retroidpocket/cdsp_dtb.mbn` | RP6 Armada OS / Android vendor |
| Adreno 740 Zap Shader（GPU 必備） | `qcom/sm8550/retroidpocket/a740_zap.mbn` | RP6 Armada OS / Android vendor |
| AW88166 雙喇叭功放調音檔 | `qcom/sm8550/retroidpocket/rp6/aw883xx_acf.bin` | RP6 Armada OS / Android vendor |
| AudioReach DSP 拓撲 | `qcom/sm8550/SM8550-RetroidPocket-I2S-tplg.bin` | `RetroidPocket/audioreach-topology` 編譯 |
| GPU SQE / GMU、VPU、WCN7850 Wi-Fi/BT | `qcom/a740_sqe.fw`、`qcom/gmu_gen70200.bin`、`qcom/vpu/vpu30_4v.mbn`、`ath12k/WCN7850/hw2.0/*`、`qca/*` | `linux-firmware-qcom` + `linux-firmware-atheros`（缺 BDF 時自 Armada OS 補齊） |

> [!CAUTION]
> **關鍵相依提醒**
>
> 若缺少 `adsp.mbn`，不只是沒有聲音，連**電池電量回報、USB-C PD 充電協定與 DP Alt Mode 外接輸出**（皆經由 `pmic-glink` → ADSP）都會一起失效。

### 3.3 Mesa / Adreno 740 與面板驅動

- OpenGL 走 `mesa`（Freedreno / FD740），Vulkan 走 `vulkan-freedreno`（Turnip）。
- 核心合流至 `linux-omarchy-aarch64` 時，務必保留 `RetroidPocket/linux` 的兩個關鍵 DPU commit：`b547718c`（`program MERGE_3D for command mode encoders`）與 `f3f22547`（`split a CRTC over two mixers`），否則 120Hz command-mode AMOLED 會花屏或黑畫面。
- 面板節點 `compatible = "retroidpocket,rp6-panel"`（`panel-visionox-vtdr6130.c`），`rotation = <270>`；觸控 `focaltech,ft5452`（`touchscreen-size-x = 1080`, `y = 1920`, `touchscreen-inverted-y`, `no-regmap-bulk-read`）。

### 3.4 AudioReach Topology + UCM2 整合

- 編譯依賴：`cmake`、`m4`、`alsa-utils`（含 `alsatplg`）、`alsa-topology-conf`。
- 核心必要音訊修正（位於 `RetroidPocket/linux`）：`q6apm-lpass`（prepare 啟動 RX port）、`soundwire/qcom`（允許最高 port 編號）、`lpass-tx-macro`（SWR_MIC10/11 路由修正）。
- DTS `sound { model = "SM8550-RetroidPocket-I2S"; }` 必須與 UCM2 檔名 `ucm2/conf.d/sm8550/SM8550-RetroidPocket-I2S.conf` 完全匹配。
- 建議以 `rp6-audio-config` 獨立打包，只新增 `RetroidPocket/SM8550/*` 與對應 `conf.d` 檔案，絕不覆寫上游 `alsa-ucm-conf` 既有檔案。

### 3.5 RSInput 手柄與桌面映射

- UART15 掛載 `compatible = "retroidpocket,rsinput"`（`CONFIG_SERIAL_DEV_BUS=y`、`CONFIG_JOYSTICK_RSINPUT=m`），供電 `vreg_bob2` + `enable-gpios = <&tlmm 12 GPIO_ACTIVE_HIGH>`。
- 裝置名稱 `"RetroidPocket Gamepad"`，VID `0x2020` / PID `0x3001`，`axis-range = 1024`。
- 使用 `inputplumber`（userspace）搭配 `99-rp6-gamepad.rules`（`/dev/uinput`），支援熱鍵切換 Gamepad / 桌面滑鼠鍵盤模式。

### 3.6 電源管理、休眠與充電

- 休眠僅支援 `s2idle`（非傳統 S3），確認 `/sys/power/mem_sleep` 為 `[s2idle]`。
- 留意 `ath12k`（WCN7850）喚醒後斷線問題，必要時加 `systemd-sleep` hook 或合入 Omarchy 7.3.8 的 `ath12k` 修正。
- 異常待機耗電排查順序：檢查 `/sys/kernel/debug/wakeup_sources`，確認 `rsinput` MCU 與 PCIe ASPM 狀態。
- 充電狀態由 `qcom_battmgr`（經 `pmic-glink`）提供 `/sys/class/power_supply/qcom-battmgr-bat`。

### 3.7 Omarchy aarch64 (`edge`) 相容性

使用 `configs/pacman-rp6-edge.conf` 統一鎖定 `pkgs.omarchy.org/edge/$arch` 與 `arm-mirror.omarchy.org/$arch/$repo`。切勿混用 `mirror.archlinuxarm.org`，待未來 `stable` 通道完整覆蓋後再切換為 `stable` + `arm-stable-mirror.omarchy.org`。

## 4. 專案結構與腳本資產

```text
omarchy-rp6/
├── README.md
├── .gitignore                         # 排除 build/、firmware-staging/、repo/、*.mbn/*.bin/*.tplg/*.img
├── docs/
│   ├── omarchy-rp6-porting-plan*.md   # 本規劃書（英／繁／簡）
│   └── rp6-live-probe.txt             # (待產生) scripts/00-probe-rp6.sh 實機探測結果
├── configs/
│   ├── pacman-rp6-edge.conf           # Omarchy aarch64 edge + [platform] repo
│   ├── kernel-rp6.fragment            # 疊加於 linux-omarchy-aarch64 config.aarch64
│   ├── mkinitcpio-rp6.conf            # SM8550 SD/UFS/PMIC/Display 必備模組
│   ├── grub-rp6.cfg                   # 無損 UEFI GRUB（顯式載入 rp6.dtb + Safe Debug）
│   └── hyprland-rp6.conf              # 掌機縮放/旋轉/觸控/外接 DP 覆寫
├── overlay/
│   ├── etc/systemd/zram-generator.conf
│   ├── etc/systemd/system/rp6-usb-gadget.service
│   ├── etc/udev/rules.d/99-rp6-gamepad.rules
│   └── usr/local/sbin/rp6-usb-gadget.sh
├── pkgbuilds/
│   ├── linux-omarchy-rp6/PKGBUILD     # RetroidPocket/linux v7.3 (provides linux-omarchy)
│   └── rp6-audio-config/PKGBUILD      # AudioReach .tplg + 無衝突 UCM2
└── scripts/
    ├── 00-probe-rp6.sh                # 唯讀探測運作中的 Armada OS (ssh rp6)
    ├── 01-extract-firmware.sh         # --from-ssh rp6 或 --from-dir 提取專有韌體並產生 SHA256SUMS
    ├── 02-build-kernel.sh             # 交叉編譯核心、模組與 rp6.dtb
    ├── 03-build-audio.sh              # 編譯 SM8550-RetroidPocket-I2S-tplg.bin + 整理 UCM2
    ├── 04-build-sd-image.sh           # pacstrap + qemu-aarch64-static 產出可燒錄 .img
    └── 05-flash-sd.sh                 # 含裝置防呆確認的安全寫入腳本
```

### 關鍵開機設定摘要（`configs/grub-rp6.cfg`）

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
> **為何 Phase 1 保留 `clk_ignore_unused pd_ignore_unused`？**
>
> Qualcomm mainline 若有驅動以模組較晚載入，核心可能在掛載 rootfs 前就關閉 bootloader 已開啟的時脈／電源域造成黑屏或掛死。Phase 1–2 保留除錯，待 Phase 3 全部穩定後再移除以最佳化待機耗電。

## 5. 風險與替代方案

| 風險 / 困難 | 等級 | 緩解對策 |
|---|---|---|
| 刷錯 `abl_a`/`abl_b` 變磚（無公開 QFIL/EDL 救磚包） | 高 | 嚴格維持 microSD 雙系統 + 原廠 UEFI（`VOL−`）；若未來動用 OpenABL 必先完整備份 `abl_a`/`abl_b`。 |
| 開機黑畫面無 log 難除錯 | 中 | 內建 Safe Debug GRUB（`modprobe.blacklist=msm`）、USB-C ECM Gadget SSH（`172.16.42.1`）與外接 DP 螢幕備援。 |
| 專有 Firmware 缺漏或版本不符 | 中 | 直接從已正常運作的 Armada OS（`ssh rp6`）備份並記錄 `SHA256SUMS`，不入公開 git repo。 |
| microSD 隨機寫入瓶頸與壽命 | 中 | A2 卡 + `zram-generator`（zstd）+ `noatime` + 限制 journald 磁碟容量。 |
| 5.5 吋掌機操作 Hyprland 人體工學 | 低 | 結合 `inputplumber`、虛擬鍵盤與 1.5× 縮放；Dock 外接螢幕鍵鼠則自動切回完整 Omarchy 桌面。 |

### 務實折衷方案

- **折衷 A（最小維護負擔）**：保留 Retroid 官方 kernel + Omarchy 官方 `arm-mirror` / `pkgs.omarchy.org` 套件庫與 Hyprland/CLI 設定，略過 `omacom/omarchy` 筆電安裝器。
- **折衷 B（Dock 優先開發）**：Phase 1–4 先接 USB-C Hub + 外接螢幕鍵鼠把 Omarchy 調到穩定，最後集中優化掌機模式（縮放、觸控、RSInput、Gamescope）。
- **折衷 C（混合雙卡 / 借鏡基線）**：保留目前能跑的 Armada OS microSD 作硬體對照組，另用第二張 A2 microSD 專門開發 Omarchy RP6，隨時可插回比較 `dmesg`、音效與效能。

## 參考來源

- [RetroidPocket/linux (retroidpocket/v7.3)](https://github.com/RetroidPocket/linux/tree/retroidpocket/v7.3)
- [RetroidPocket/audioreach-topology (v1.0.5)](https://github.com/RetroidPocket/audioreach-topology/tree/retroidpocket/v1.0.5)
- [RetroidPocket/alsa-ucm-conf (v1.2.16)](https://github.com/RetroidPocket/alsa-ucm-conf/tree/retroidpocket/v1.2.16)
- [omacom/omarchy-iso](https://github.com/omacom/omarchy-iso)
- [omacom/omarchy-pkgs](https://github.com/omacom/omarchy-pkgs)
- [armada-os/armada](https://github.com/armada-os/armada)
