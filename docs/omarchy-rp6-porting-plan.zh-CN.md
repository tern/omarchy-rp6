# Omarchy × Retroid Pocket 6 (QCS8550) 原生移植规划书

[English](omarchy-rp6-porting-plan.md) | [繁體中文](omarchy-rp6-porting-plan.zh-TW.md) | **简体中文**

*Technical Blueprint · Native Arch Linux / Hyprland Handheld Port*

基于 `RetroidPocket/linux`（`retroidpocket/v7.3`）与官方 Omarchy aarch64（`edge`）软件源，以**无损原厂 UEFI（`VOL−`）+ microSD 双系统**为优先路线，打造非 proot / chroot 的原生 Omarchy 掌机系统。

| 字段 | 数值 |
|---|---|
| 设备 | Retroid Pocket 6 (RP6) |
| Target SoC | QCS8550 / SM8550 |
| GPU / Vulkan | Adreno 740 (Turnip) |
| Display Panel | VTDR6130 1080×1920@120 |
| Memory Page | 4KB Native（利于 FEX） |
| Kernel | Linux 7.3 (Mainline) |
| Current OS (SD) | Armada OS（已可启动） |
| Boot Mode | Stock UEFI + GRUB + DTB |
| Repo | `tern/omarchy-rp6` |
| 更新日期 | 2026-12-21 |

## 0. 真机探测与前置环境状态

> [!TIP]
> **重大利好：RP6 已成功在 microSD 上跑起 Armada OS**
>
> 这代表 RP6 的启动链（UEFI / OpenABL）、microSD 读写、屏幕点亮与专有固件组合都已经在你的真机上验证成功。我们可以直接从当前运行中的 Armada OS 系统内读取并备份 `/usr/lib/firmware/qcom/...`、`aw883xx_acf.bin`、启动参数与 `dmesg` 基线，**无需再自行解包 Android OTA 或 root 设备**！

> [!TIP]
> **Live RP6 Probe 完成（Armada OS 20261109.dfed5d6 / Linux 7.2.6）**
>
> 已通过 `./scripts/00-probe-rp6.sh` 完成只读探测（完整快照：[docs/rp6-live-probe.txt](rp6-live-probe.txt)），并以 `./scripts/01-extract-firmware.sh --from-ssh rp6` 提取并验证全部必要固件（`SHA256SUMS` 全部通过，排除在 git 之外）。
>
> - **UEFI 状态：**确认存在 `/sys/firmware/efi`（含 `efivars` 与 `esrt`）。
> - **microSD 布局：**`mmcblk0`（953.6G）分为 `p1` 501M vfat (`ARMADA`, `/boot/efi`)、`p2` 1G ext4 (`/boot`)、`p3` 952.1G btrfs (`/`)。
> - **真机验证 cmdline：**已同步加入 `allow_mismatched_32bit_el0 fw_devlink.strict=1 pcie_ports=compat psi=1 cpufreq.default_governor=schedutil swiotlb=8192` 至 `configs/grub-rp6.cfg`。
> - **已提取固件（`firmware-staging/`）：**`adsp.mbn` (28M)、`adsp_dtb.mbn` (16K)、`aw883xx_acf.bin` (84K)、`adspr.jsn` / `adsps.jsn` / `adspua.jsn` / `battmgr.jsn`、`cdsp.mbn` (6.8M, 自 `ayn/`)、`cdsp_dtb.mbn` (8K, 自 `ayn/`)、`a740_zap.mbn` (12K, 自 `.xz` 解压)。
> - **真机加载额外模块：**已补入 `CONFIG_ATH12K_WIFI7=m`、`CONFIG_VIDEO_QCOM_IRIS=m`、`CONFIG_INPUT_QCOM_SPMI_HAPTICS=m`（`qcom_hv_haptics`，供 `rsinput` 震动）至 `configs/kernel-rp6.fragment`。
> - **显示 / 电源 / 休眠：**`card1-DSI-1` 原生 `1080x1920`（双模式）、`card1-DP-1`、`renderD128`、`[s2idle] deep`；`inputplumber.service` 运行中。

| 开发机检查项目 | 状态 | 说明 / 待处理事项 |
|---|---|---|
| Host 环境 | OK | Omarchy x86_64 主机（`7.3.8-1-omarchy`）· 建议保留 ≥30 GB 可用空间 |
| Cross Compiler / QEMU | 注意 | `aarch64-linux-gnu-gcc`（Arm GNU Toolchain 14.2.1）；`qemu-aarch64` binfmt 已启用 |
| 镜像与音频编译工具 | OK | `cmake`、`alsatplg`、`m4`、`dtc`、`pahole`、`flex`、`bison`、`openssl`、`parted`、`mkfs.vfat`、`mkfs.ext4`、`mkfs.btrfs`、`bsdtar` |
| 缺少软件包 | 待安装 | `sudo pacman -S --needed bc arch-install-scripts`（内核编译与 `pacstrap`/`arch-chroot` 必备） |
| GitHub CLI | OK | 可选；已授权 `repo` 权限以供发布 |

## 1. 整体架构与技术路线建议

### 开源方案对比与取舍

| 参考项目 | 解决场景 | 核心技术栈 | 与当前需求差异 | 采纳 / 排除理由 |
|---|---|---|---|---|
| **ROCKNIX** (`SM8550`) | 模拟器掌机（EmulationStation） | Buildroot 只读 SquashFS + OpenABL | 非 Arch、非完整桌面发行版 | **参考**：硬件启用与 OpenABL；**排除**：只读 SquashFS 基础 |
| **Armada OS** (`armada-os/armada`) | 类 SteamOS ARM 掌机（Steam + FEX + KDE） | Fedora `bootc` + ROCKNIX kernel/OpenABL + `dtbloader` + `inputplumber` | Fedora 不可变系统，非 Arch / Hyprland | **高度参考**：`dtbloader`、`inputplumber`、FEX/Turnip、现成 RP6 固件来源 |
| **Omarchy aarch64** (`omacom/omarchy*`) | Snapdragon X 笔记本原生 Arch + Hyprland | Omarchy 自建 ALARM mirror + `[omarchy]` repo + `linux-omarchy-aarch64` (`7.3.8`) | 默认面向笔记本（Windows 固件提取、多机型 UKI/Limine） | **直接采纳**：作为用户空间、软件源与 Kconfig 基础 |
| **Omarchy Pocket** (`pocket-nexus/omarchy-pocket`) | 轻量掌机外壳（`proot` / PocketJS） | Android 上层容器 + PocketJS shell | 非原生 Linux、非真实 Hyprland | **排除**：容器架构（仅可参考小屏幕排版思路） |

```mermaid
flowchart LR
    UEFI["STOCK / OPENABL — RP6 UEFI (VOL-): 零改动内部 abl 分区"]
    GRUB["ESP FAT32 (p1, 512M) — GRUB AA64 + DTB: 显式加载 rp6.dtb 防黑屏"]
    KERNEL["KERNEL + INITRAMFS — linux-omarchy-rp6 7.3: VTDR6130, RSInput, MSM"]
    ROOTFS["ROOTFS (p2, ext4 / Btrfs) — Omarchy aarch64 + Hyprland: Turnip, AudioReach, InputPlumber"]
    FW["FW LAYER (/usr/lib/firmware/qcom/sm8550/retroidpocket/): adsp.mbn, adsp_dtb.mbn, cdsp.mbn, cdsp_dtb.mbn, a740_zap.mbn, aw883xx_acf.bin, SM8550-RetroidPocket-I2S-tplg.bin"]

    UEFI --> GRUB --> KERNEL --> ROOTFS
    FW -.-> KERNEL
    FW -.-> ROOTFS
```

### 1.1 推荐基础方式：干净 `pacstrap` + Omarchy aarch64 镜像源 + 本地 `[platform]` Repo

- **排除直接拆改 `omarchy-snapdragon.iso`**：ISO 安装向导绑定笔记本磁盘加密/Limine/systemd-boot 与 Windows 固件提取逻辑，改装成本高且难以跟踪上游。
- **采纳干净 `pacstrap` + `configs/pacman-rp6-edge.conf`**：直接对齐 `omacom/omarchy-iso` 官方的 `configs/pacman-online-aarch64-edge.conf`：
  - `[platform]`（最高优先级，放 `linux-omarchy-rp6`、`rp6-audio-config`、`rp6-firmware`）
  - `[omarchy]` → `https://pkgs.omarchy.org/edge/$arch`
  - `[core]` / `[extra]` / `[alarm]` / `[aur]` → `https://arm-mirror.omarchy.org/$arch/$repo`
- 务必使用 Omarchy 官方同步镜像源，避免上游 Arch Linux ARM 与 `hyprland` / `aquamarine` ABI 不同步。

### 1.2 Kernel 策略：两阶段推进（同为 Linux 7.3 基线）

核实结果显示 **`omacom/omarchy-pkgs` 的 `linux-omarchy-aarch64`（`7.3.8`）与 `RetroidPocket/linux`（`retroidpocket/v7.3`，基线 `c03c1a14`）同处 Linux 7.3 系列**，且 RP6 专属改动非常集中（约 12 个 commit）。

1. **Phase 1–3（Bring-up 期）**：直接编译 `RetroidPocket/linux`（`retroidpocket/v7.3`），并以 `linux-omarchy-aarch64` 的 `config.aarch64` 为底，叠加 `configs/kernel-rp6.fragment`（不要用裸 mainline `defconfig`，它缺 Btrfs、zram、cgroup v2、nftables、overlayfs）。打包为 `linux-omarchy-rp6` 并声明 `provides=('linux-omarchy')`。
2. **Phase 4+（长期维护期）**：将 RP6 的 ~12 个关键 commit（DTS、`rsinput`、`panel-visionox-vtdr6130`、`leds-htr3212`、2 个 DPU command-mode 补丁、3 个音频/SoundWire 补丁）以补丁序列形式 rebase 进 `linux-omarchy-aarch64`，即可同时享有 Omarchy 的 **BORE 调度器、ADIOS I/O 调度器**与 `ath12k`/`drm/msm` 修复。

### 1.3 Boot 方式对比

| 方案 | 原理 | 优点 | 缺点 / 风险 | 建议定位 |
|---|---|---|---|---|
| **A. 原厂 UEFI (`VOL−`) + GRUB** | SD 卡 FAT32 ESP 放 `EFI/BOOT/BOOTAA64.EFI`，由 `grub.cfg` 显式执行 `devicetree` | **零碰内部 `abl_a`/`abl_b`**，拔卡即回 Android，无变砖风险 | 启动进 Linux 需按住 `VOL−` 选 UEFI | **Phase 1–3 首选** |
| **B. OpenABL / ROCKNIX ABL + `dtbloader`** | 刷入定制 OpenABL 至 `abl_a`/`abl_b`（目前部分 Armada 安装方式使用） | 可设默认启动 Linux、支持 UEFI 变量（需 QSEECOM 补丁） | RP6 **无公开 QFIL/EDL 救砖包**，刷坏风险极高 | **Phase 4 选配**（若已装则可直接沿用） |
| **C. `fastboot boot`** | USB 传送临时 `boot.img`（`Image.gz` + DTB 拼接） | 快速验证新编内核，免拔插 SD 卡 | 仅单次启动生效，需解锁 bootloader | **开发调试辅助** |

> 备注：实际探测 RP6（Armada OS）后即可确认当前这台设备是走 Stock UEFI（`EFI/BOOT/BOOTAA64.EFI`）还是已刷 OpenABL，届时 `grub-rp6.cfg` 与 SD 卡分区可完全兼容沿用。

## 2. 分阶段实现步骤

### Phase 1：最小可行版本（microSD 启动进入 Shell）— *MVP · 当前目标*

1. 从现有 Armada OS（`ssh rp6`）通过 `./scripts/01-extract-firmware.sh --from-ssh rp6` 提取 RP6 专有固件至 `firmware-staging/`。
2. 执行 `./scripts/02-build-kernel.sh` 交叉编译 `Image`、modules 与 `qcom/qcs8550-retroidpocket-rp6.dtb`（先确认 host 已安装 `bc`）。
3. 执行 `./scripts/03-build-audio.sh`（可立即在本机验证）编译 `SM8550-RetroidPocket-I2S-tplg.bin` 并整理 3 个 UCM2 文件。
4. 执行 `./scripts/04-build-sd-image.sh` 产出 GPT microSD 镜像：`p1` 为 512MiB FAT32（`OMARCHY_ESP`），`p2` 为 ext4（或 `--fs btrfs`，`OMARCHY_ROOT`）。
5. 默认启用 `rp6-usb-gadget.service`（USB-C ECM `172.16.42.1/24`）与 Safe Debug GRUB 条目（`modprobe.blacklist=msm`），即使黑屏也能通过 USB SSH 抓 `dmesg`。

**验收标准：**启动进入 `login:`（或 USB SSH 可登录），`uname -a` 为 `7.3.x-rp6`，`lsblk` 可同时看到 `mmcblk0` 与内部 UFS（`sda..sdf`）。

### Phase 2：基本桌面（Hyprland）与输入可用 — *Graphics & Input*

- 安装 `mesa`、`vulkan-freedreno`、`hyprland`、`aquamarine`、`xdg-desktop-portal-hyprland`、终端与 `wvkbd`（虚拟键盘）。
- 确认 `/dev/dri/card0`（`msm`）与 `renderD128` 出现，`dmesg | grep -iE "adreno|zap|msm"` 无缺少 `a740_zap.mbn` / `a740_sqe.fw` / `gmu_gen70200.bin`。
- 应用 `configs/hyprland-rp6.conf` 处理 Visionox VTDR6130 面板旋转（原生 1080×1920，DTS 已标 `rotation = <270>`，避免 DRM + Hyprland 双重旋转）与 FocalTech `ft5452` 触控坐标对齐。
- 以 `evtest` 验证 `RetroidPocket Gamepad`（`uart15`，VID `0x2020` / PID `0x3001`，`axis-range = 1024`）。

**验收标准：**`hyprctl monitors` 显示 `DSI-1` 横屏 `1920x1080@120Hz`，`vulkaninfo` 识别为 Adreno 740 / Turnip，触控精准。

### Phase 3：音频、Wi-Fi/蓝牙、电源管理、风扇与手柄完整可用 — *Full Hardware*

- **音频**：整合 `rp6-audio-config`（`SM8550-RetroidPocket-I2S-tplg.bin` + UCM2）与 `aw883xx_acf.bin`，启动 PipeWire/WirePlumber，确认内置双扬声器、3.5mm 耳机、麦克风与 USB-C DP 音频自动切换。
- **Wi-Fi / 蓝牙**：`ath12k_pci`（`17cb:1107`，WCN7850 hw2.0）+ `hci_uart`/`btqca`（`uart14`）。
- **温控风扇**：检查 DTS 内置 `pwm_fan` 与 50°C–80°C active thermal trips（`/sys/class/hwmon/` 与 `cooling_device*`）。
- **电源 / DP / RGB**：`pmic-glink`（`qcom-battmgr-bat`）、USB-C PD 角色切换与 DP Alt Mode、`leds-htr3212`（`/sys/class/leds/l:*`, `r:*`）、`systemctl suspend`（`s2idle`）唤醒测试。
- **手柄桌面映射**：部署 `inputplumber`（与 Armada/SteamOS 同源），一键切换“手柄模式 ↔ 桌面鼠标键盘模式”。

### Phase 4：Omarchy 软件包与体验整合 — *Omarchy Integration*

- 对齐 `omacom/omarchy` 软件包清单：`omarchy-base.packages` + `omarchy-aarch64.packages`（`zram-generator`、`pipewire-jack`、`gst-plugin-pipewire`）+ Qualcomm 相关（取 `linux-firmware-qcom`、`vulkan-freedreno`，**排除** Windows 专用的 `qcom-firmware-extract` 与笔记本 UKI 用的 `systemd-stub-omarchy`）。
- 掌机调校皆放用户覆盖层（`~/.config/hypr/`），不破坏 `omarchy update`：`DSI-1` 建议缩放 `1.5`（逻辑 1280×720），外接显示器自动切换 `1.0`。
- `/etc/pacman.conf` 维持 `[platform]` 置顶，并以 `linux-omarchy-rp6` 的 `provides`/`conflicts`（或 `IgnorePkg`）保护 RP6 内核不被笔记本版覆盖。
- 引入 Btrfs + Snapper 快照回滚，降低实验性更新风险。

### Phase 5（可选）：Steam / FEX / Gamescope 游戏模式 — *Optional Gaming*

- RP6 QCS8550 为原生 **4KB 分页**，比 Apple Silicon（16KB，需 `aurora-userpages` / `muvm`）更单纯，可直接参考 Armada OS 采用原生 `fex-emu` + x86_64/x86 RootFS + Thunking（转发至宿主 `vulkan-freedreno` / Turnip）跑 Steam + Proton。
- 可建立独立 `gamescope-session` 与 Omarchy Hyprland 桌面双模式切换。
- 不直接安装 `omacom/omarchy-pkgs` 的 `omarchy-steam-fex`（该软件包硬依赖 Apple Silicon 专属包）。

## 3. 关键技术细节与注意事项

### 3.1 设备树（Device Tree）与硬件识别

- 主要文件：`arch/arm64/boot/dts/qcom/qcs8550-retroidpocket-rp6.dts` 与 `qcs8550-retroidpocket-common.dtsi`。
- 识别属性：`compatible = "retroidpocket,rp6", "qcom,qcs8550", "qcom,sm8550";`、`qcom,msm-id = <603 0x20000>;`、`qcom,board-id = <0x1001f 0>;`。
- 原厂 UEFI 只会传入极简 DTB，缺面板/电源/音频/手柄节点；**GRUB 必须显式指定 `devicetree /dtbs/qcom/qcs8550-retroidpocket-rp6.dtb`**（若改 `systemd-boot` 则须 chainload `dtbloader`）。

### 3.2 Qualcomm 专有固件完整清单

| 子系统 / 用途 | 目标路径（`/usr/lib/firmware/` 下） | 来源 |
|---|---|---|
| ADSP（音频、`pmic-glink` 电量、PD/DP、传感器） | `qcom/sm8550/retroidpocket/rp6/adsp.mbn`<br>`qcom/sm8550/retroidpocket/rp6/adsp_dtb.mbn` | RP6 Armada OS / Android vendor |
| CDSP（计算 DSP） | `qcom/sm8550/retroidpocket/cdsp.mbn`<br>`qcom/sm8550/retroidpocket/cdsp_dtb.mbn` | RP6 Armada OS / Android vendor |
| Adreno 740 Zap Shader（GPU 必备） | `qcom/sm8550/retroidpocket/a740_zap.mbn` | RP6 Armada OS / Android vendor |
| AW88166 双扬声器功放调音文件 | `qcom/sm8550/retroidpocket/rp6/aw883xx_acf.bin` | RP6 Armada OS / Android vendor |
| AudioReach DSP 拓扑 | `qcom/sm8550/SM8550-RetroidPocket-I2S-tplg.bin` | `RetroidPocket/audioreach-topology` 编译 |
| GPU SQE / GMU、VPU、WCN7850 Wi-Fi/蓝牙 | `qcom/a740_sqe.fw`、`qcom/gmu_gen70200.bin`、`qcom/vpu/vpu30_4v.mbn`、`ath12k/WCN7850/hw2.0/*`、`qca/*` | `linux-firmware-qcom` + `linux-firmware-atheros`（缺 BDF 时自 Armada OS 补齐） |

> [!CAUTION]
> **关键依赖提醒**
>
> 若缺少 `adsp.mbn`，不只是没有声音，连**电池电量上报、USB-C PD 充电协议与 DP Alt Mode 外接输出**（均经由 `pmic-glink` → ADSP）都会一起失效。

### 3.3 Mesa / Adreno 740 与面板驱动

- OpenGL 走 `mesa`（Freedreno / FD740），Vulkan 走 `vulkan-freedreno`（Turnip）。
- 内核合流至 `linux-omarchy-aarch64` 时，务必保留 `RetroidPocket/linux` 的两个关键 DPU commit：`b547718c`（`program MERGE_3D for command mode encoders`）与 `f3f22547`（`split a CRTC over two mixers`），否则 120Hz command-mode AMOLED 会花屏或黑屏。
- 面板节点 `compatible = "retroidpocket,rp6-panel"`（`panel-visionox-vtdr6130.c`），`rotation = <270>`；触控 `focaltech,ft5452`（`touchscreen-size-x = 1080`, `y = 1920`, `touchscreen-inverted-y`, `no-regmap-bulk-read`）。

### 3.4 AudioReach Topology + UCM2 整合

- 编译依赖：`cmake`、`m4`、`alsa-utils`（含 `alsatplg`）、`alsa-topology-conf`。
- 内核必要音频修复（位于 `RetroidPocket/linux`）：`q6apm-lpass`（prepare 启动 RX port）、`soundwire/qcom`（允许最高 port 编号）、`lpass-tx-macro`（SWR_MIC10/11 路由修复）。
- DTS `sound { model = "SM8550-RetroidPocket-I2S"; }` 必须与 UCM2 文件名 `ucm2/conf.d/sm8550/SM8550-RetroidPocket-I2S.conf` 完全匹配。
- 建议以 `rp6-audio-config` 独立打包，只新增 `RetroidPocket/SM8550/*` 与对应 `conf.d` 文件，绝不覆盖上游 `alsa-ucm-conf` 既有文件。

### 3.5 RSInput 手柄与桌面映射

- UART15 挂载 `compatible = "retroidpocket,rsinput"`（`CONFIG_SERIAL_DEV_BUS=y`、`CONFIG_JOYSTICK_RSINPUT=m`），供电 `vreg_bob2` + `enable-gpios = <&tlmm 12 GPIO_ACTIVE_HIGH>`。
- 设备名称 `"RetroidPocket Gamepad"`，VID `0x2020` / PID `0x3001`，`axis-range = 1024`。
- 使用 `inputplumber`（用户空间）配合 `99-rp6-gamepad.rules`（`/dev/uinput`），支持快捷键切换手柄 / 桌面鼠标键盘模式。

### 3.6 电源管理、休眠与充电

- 休眠仅支持 `s2idle`（非传统 S3），确认 `/sys/power/mem_sleep` 为 `[s2idle]`。
- 留意 `ath12k`（WCN7850）唤醒后断线问题，必要时加 `systemd-sleep` hook 或合入 Omarchy 7.3.8 的 `ath12k` 修复。
- 异常待机耗电排查顺序：检查 `/sys/kernel/debug/wakeup_sources`，确认 `rsinput` MCU 与 PCIe ASPM 状态。
- 充电状态由 `qcom_battmgr`（经 `pmic-glink`）提供 `/sys/class/power_supply/qcom-battmgr-bat`。

### 3.7 Omarchy aarch64 (`edge`) 兼容性

使用 `configs/pacman-rp6-edge.conf` 统一锁定 `pkgs.omarchy.org/edge/$arch` 与 `arm-mirror.omarchy.org/$arch/$repo`。切勿混用 `mirror.archlinuxarm.org`，待未来 `stable` 通道完整覆盖后再切换为 `stable` + `arm-stable-mirror.omarchy.org`。

## 4. 项目结构与脚本资产

```text
omarchy-rp6/
├── README.md
├── .gitignore                         # 排除 build/、firmware-staging/、repo/、*.mbn/*.bin/*.tplg/*.img
├── docs/
│   ├── omarchy-rp6-porting-plan*.md   # 本规划书（英／繁／简）
│   └── rp6-live-probe.txt             # (待生成) scripts/00-probe-rp6.sh 真机探测结果
├── configs/
│   ├── pacman-rp6-edge.conf           # Omarchy aarch64 edge + [platform] repo
│   ├── kernel-rp6.fragment            # 叠加于 linux-omarchy-aarch64 config.aarch64
│   ├── mkinitcpio-rp6.conf            # SM8550 SD/UFS/PMIC/Display 必备模块
│   ├── grub-rp6.cfg                   # 无损 UEFI GRUB（显式加载 rp6.dtb + Safe Debug）
│   └── hyprland-rp6.conf              # 掌机缩放/旋转/触控/外接 DP 覆写
├── overlay/
│   ├── etc/systemd/zram-generator.conf
│   ├── etc/systemd/system/rp6-usb-gadget.service
│   ├── etc/udev/rules.d/99-rp6-gamepad.rules
│   └── usr/local/sbin/rp6-usb-gadget.sh
├── pkgbuilds/
│   ├── linux-omarchy-rp6/PKGBUILD     # RetroidPocket/linux v7.3 (provides linux-omarchy)
│   └── rp6-audio-config/PKGBUILD      # AudioReach .tplg + 无冲突 UCM2
└── scripts/
    ├── 00-probe-rp6.sh                # 只读探测运行中的 Armada OS (ssh rp6)
    ├── 01-extract-firmware.sh         # --from-ssh rp6 或 --from-dir 提取专有固件并生成 SHA256SUMS
    ├── 02-build-kernel.sh             # 交叉编译内核、模块与 rp6.dtb
    ├── 03-build-audio.sh              # 编译 SM8550-RetroidPocket-I2S-tplg.bin + 整理 UCM2
    ├── 04-build-sd-image.sh           # pacstrap + qemu-aarch64-static 产出可刷写 .img
    └── 05-flash-sd.sh                 # 含设备防误操作确认的安全写入脚本
```

### 关键启动配置摘要（`configs/grub-rp6.cfg`）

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
> **为何 Phase 1 保留 `clk_ignore_unused pd_ignore_unused`？**
>
> Qualcomm mainline 若有驱动以模块较晚加载，内核可能在挂载 rootfs 前就关闭 bootloader 已开启的时钟／电源域造成黑屏或挂死。Phase 1–2 保留调试，待 Phase 3 全部稳定后再移除以优化待机耗电。

## 5. 风险与替代方案

| 风险 / 困难 | 等级 | 缓解对策 |
|---|---|---|
| 刷错 `abl_a`/`abl_b` 变砖（无公开 QFIL/EDL 救砖包） | 高 | 严格维持 microSD 双系统 + 原厂 UEFI（`VOL−`）；若未来动用 OpenABL 必先完整备份 `abl_a`/`abl_b`。 |
| 启动黑屏无日志难调试 | 中 | 内置 Safe Debug GRUB（`modprobe.blacklist=msm`）、USB-C ECM Gadget SSH（`172.16.42.1`）与外接 DP 显示器备援。 |
| 专有固件缺漏或版本不符 | 中 | 直接从已正常运行的 Armada OS（`ssh rp6`）备份并记录 `SHA256SUMS`，不入公开 git repo。 |
| microSD 随机写入瓶颈与寿命 | 中 | A2 卡 + `zram-generator`（zstd）+ `noatime` + 限制 journald 磁盘容量。 |
| 5.5 寸掌机操作 Hyprland 人体工学 | 低 | 结合 `inputplumber`、虚拟键盘与 1.5× 缩放；Dock 外接显示器键鼠则自动切回完整 Omarchy 桌面。 |

### 务实折中方案

- **折中 A（最小维护负担）**：保留 Retroid 官方 kernel + Omarchy 官方 `arm-mirror` / `pkgs.omarchy.org` 软件源与 Hyprland/CLI 配置，跳过 `omacom/omarchy` 笔记本安装器。
- **折中 B（Dock 优先开发）**：Phase 1–4 先接 USB-C Hub + 外接显示器键鼠把 Omarchy 调到稳定，最后集中优化掌机模式（缩放、触控、RSInput、Gamescope）。
- **折中 C（混合双卡 / 借镜基线）**：保留目前能跑的 Armada OS microSD 作硬件对照组，另用第二张 A2 microSD 专门开发 Omarchy RP6，随时可插回比较 `dmesg`、音效与性能。

## 参考来源

- [RetroidPocket/linux (retroidpocket/v7.3)](https://github.com/RetroidPocket/linux/tree/retroidpocket/v7.3)
- [RetroidPocket/audioreach-topology (v1.0.5)](https://github.com/RetroidPocket/audioreach-topology/tree/retroidpocket/v1.0.5)
- [RetroidPocket/alsa-ucm-conf (v1.2.16)](https://github.com/RetroidPocket/alsa-ucm-conf/tree/retroidpocket/v1.2.16)
- [omacom/omarchy-iso](https://github.com/omacom/omarchy-iso)
- [omacom/omarchy-pkgs](https://github.com/omacom/omarchy-pkgs)
- [armada-os/armada](https://github.com/armada-os/armada)
