# omarchy-rp6

[English](README.md) | [繁體中文](README.zh-TW.md) | **简体中文**

为 **Retroid Pocket 6（RP6，Qualcomm QCS8550 / SM8550，Adreno 740）** 打造的原生（native）**Omarchy 4.6.3（Arch Linux ARM64 + Hyprland 0.57.2 + Quickshell）** 移植项目。

全程采用**无损原厂 UEFI（`VOL−`）+ microSD 双系统**路线，不使用 proot / chroot，也**不会写入内部 UFS、`abl_a` 或 `abl_b` 分区**。

完整技术规划书：[docs/omarchy-rp6-porting-plan.zh-CN.md](docs/omarchy-rp6-porting-plan.zh-CN.md)

真机验收与交接记录：[docs/AGY-HANDOFF.zh-CN.md](docs/AGY-HANDOFF.zh-CN.md)

<p align="center">
  <img src="docs/images/rp6-omarchy.png" width="920" alt="Retroid Pocket 6 运行 Omarchy 桌面">
</p>

机身是灰色 RP6 正面照（十字键在上、右侧彩色按键）。屏幕是这台机器在 2026-12-24 22:23 的 `grim` 截图。

## 目录

- [真机验证状态](#真机验证状态2026-12-26phase-14a-已通过phase-4b-推进中)
- [掌机大图标启动器与游戏模式](#掌机大图标启动器与游戏模式)
  - [Steam／Proton 游玩注意事项](#steamproton-游玩注意事项)
  - [Decky Loader 与 RP6 Agent Doctor（AI 游戏调试插件）](#decky-loader-与-rp6-agent-doctorai-游戏调试插件)
  - [RP6 Power Control（四档性能 Decky 插件）](#rp6-power-control四档性能-decky-插件)
- [屏幕键盘（Squeekboard + Fcitx5）](#屏幕键盘squeekboard--fcitx5)
- [中文语音听写与朗读](#中文语音听写与朗读)
- [架构与内核补丁](#架构与内核补丁)
- [目录结构](#目录结构)
- [前置依赖（x86_64 Arch / Omarchy 开发机）](#前置依赖x86_64-arch--omarchy-开发机)
- [完整构建与部署流程](#完整构建与部署流程)
  - [Phase 1：构建与刷写可启动 microSD 镜像](#phase-1构建与刷写可启动-microsd-镜像)
  - [Phase 2–5：在真机部署完整 Omarchy 4.6.3 桌面、扩容与游戏模式](#phase-25在真机部署完整-omarchy-463-桌面扩容与游戏模式)
- [重要安全提示与致谢](#重要安全提示与致谢)
- [许可证](#许可证)

## 真机验证状态（2026-12-26，Phase 1–4A 已通过、Phase 4B 推进中）

| 子系统 | 状态 | 备注 |
|---|---|---|
| 内核与启动 | ✅ 正常 | `7.3.0-omarchy-rp6+`，原厂 UEFI（`VOL−`）+ standalone GRUB AA64 + `OMARCHY_ESP` / `OMARCHY_ROOT` |
| 内置屏幕 | ✅ 正常 | Visionox VTDR6130 `1080×1920@120Hz` DSC AMOLED，`fbcon=rotate:3` / Wayland `transform=1`（正立横屏、`scale=1.5`），冷／热重启直接点亮 |
| GPU 加速 | ✅ 正常 | Freedreno FD740 OpenGL 4.6 / GLES 3.2、Turnip Adreno 740 Vulkan 1.4.363（Mesa 26.3.2） |
| 触控 | ✅ 正常 | FocalTech FT5452（`generic ft5x06 (8d)`），`input.touchdevice.transform = 1`，四象限点击精准对齐 |
| 手柄 | ✅ 正常 | `RetroidPocket Gamepad`（`rsinput`, `0x2020:0x3001`, `event1` / `js0`）模拟摇杆与扳机实时读取正常 |
| 音频 | ✅ 正常 | AudioReach + `SM8550-RetroidPocket-I2S` + `snd-soc-aw88166` 双扬声器立体声（440Hz 实听通过）+ PipeWire / WirePlumber / RTKit |
| 蓝牙 5.4 | ✅ 正常 | WCN7850 `hci0` 通过 `rp6-bt-bdaddr.service` 设置固定本地管理地址（`02:52:50:XX:YY:ZZ`），`bt-agent` 自动就绪 |
| Wi-Fi 7 | ✅ 正常 | WCN7850 `wlp1s0`（`ath12k_wifi7`）已验证 5GHz AP 连接与软件包下载 |
| USB-C 调试网络 | ✅ 正常 | `rp6-usb-gadget.service`（USB ECM `172.16.42.1/24`）免密码 SSH |
| 电源／温控／背光 | ✅ 正常 | `upower`（`qcom-battmgr-bat`）、`omarchy-power-profiles-daemon`、`pwmfan`、`brightnessctl`（屏幕与 RGB 摇杆灯） |
| 完整桌面 | ✅ 正常 | `omarchy 4.6.3-1` + `greetd`（`graphical.target` 自动登录 `tty1`）+ `Quickshell`（顶部状态栏、App Grid dock、`.webp` 壁纸），system/user failed units 均为 `0`，无 polkit 弹窗 |
| microSD 扩容 | ✅ 正常 | `19-phase4-expand-rootfs.sh` 已验证在线扩展 `OMARCHY_ROOT`（ext4）至 1 TB microSD 完整容量（`953.1 GiB` / `895 GiB` 可用） |
| 掌机 UX / 休眠 | ✅ Phase 4B | 已验证 `s2idle`、桌面摇杆／面键／右摇杆切换、主题化 Squeekboard + Fcitx5 屏幕键盘（英文／注音／行列30，双手分栏与居中）、中文语音读写（`voxtype-bin 1.4.0` + `SenseVoiceSmall-Q8_0.gguf` + `opencc s2twp`、双轨 `rp6-tts`、PipeWire `rnnoise`）、`rp6.launcher` 大图标掌机启动器（`SUPER+SHIFT+L`、顶部栏＋Dock）、`rp6-gaming-mode`（`steam`/`retroarch`/`ppsspp`）、`rp6-ui-scale`（`1.5×`/`2.0×`）、`rp6-screen-off`、`rp6-backlight.service`、`rp6-mirror`（`wayvnc`）、`rp6-fand` / `rp6-fan-mode` 风扇曲线、`zram-generator`（`5.6G` `lzo-rle`）与 `journald` 上限（`64M` / `14day`）。Desktop 模式 `M1` 送 `Super+Ctrl+T`、`M2` 送 `Super+W`（关闭窗口）、`X` 送 `Backspace`、`Start` 为 Push-to-Talk 语音听写（`KeyF14` → `XF86Launch5`）；Gamepad 模式保持原游戏手柄定义 |
| 外接扩展 / 游戏 | 🚧 Phase 4 | 已安装 `steam`、`fex-emu`、`fex-emu-steam`、`retroarch`、`ppsspp`。已通过 `rp6-fex-mesa.service` 在 `fex-emu-rootfs-arch` 上叠加 x86_64/i686 Turnip + Freedreno，`FEXBash vulkaninfo` 已可识别 `Turnip Adreno (TM) 740`（Mesa `26.3.1`）。内置麦克风收音已实测通过（`peak=19143/32767`）。Steam + `Proton Experimental (ARM64)` / `FEX-Emu` 已完成 [**24 / 24** 款已安装游戏启动验证](docs/tested-games.zh-CN.md)（应用 `STEAM_COMPAT_GRAPHICS_PROVIDER` 与 `~/.steam/sdk{64,32}` 后有 22 款可直接启动，另含 *Into the Breach* 与 *Hades II* 单游戏修复；《群侠传：幸存者》AppID `4957110` 已实机验证 Freedreno FD740 OpenGL 4.6 稳定 60 FPS、PipeWire 48 kHz 音频与云存档）。内核 `7.3.0-omarchy-rp6+ #6` 已集成 `drm/msm` GPU 恢复死锁补丁 `0008`–`0009`。已安装 Decky Loader `v4.0.0` ARM64（`plugin_loader.service`）与独立维护的 [RP6 Agent Doctor](https://github.com/tern/decky-agent-doctor) QAM 调试插件（`25-phase4-decky-agent-doctor.sh`），并完成真机故障注入与修复验证（`codex` 诊断出 `WINEDLLOVERRIDES=opengl32=d` 并恢复正常启动）。DP Alt Mode、DP0 音频与 3.5mm 耳机尚未验证 |

## 掌机大图标启动器与游戏模式

- **`rp6.launcher`（Omarchy 原生插件）**：按下 `Select`（Desktop 模式）或 `SUPER + SHIFT + L`、点击顶部栏手柄图标或底部 Dock 四色网格图标，即可打开跟随主题配色的超大图标启动器（**常用 Apps**、**游戏模式**、**掌机快控** 三个标签页）。支持直接触控或纯手柄操作（方向键／左摇杆移动、`A`/`Enter` 执行、`L1`/`R1` 切分页、`B`/`Esc` 关闭）。
- **独立 Gamescope 游戏模式（Phase 5，`26-phase5-gamescope-session.sh`）**：保留 Omarchy 原生 `greetd` + `uwsm` + Plymouth，通过 `rp6-session-launcher` 切换 **Omarchy 桌面 ↔ 独立 DRM `gamescope` + `mangoapp` + Steam Gamepad UI 会话**（默认开机进桌面，可用 `rp6-session-select set-default gamescope` 更改；连续 2 次短时间退出自动退回桌面）。从 `rp6.launcher`“**独立游戏模式**”或执行 `rp6-session-select gamescope` 即可切换（通过 `rp6-input-mode gamescope` 将 InputPlumber 切至原生 **`deck-uhid`**（`28de:12f0`）Steam Deck 目标并加载 `rp6-gamescope.yaml`、切换 `balanced` 风扇与固定 `linux_arm64_stable` 通道避免 `-steamos3` 切回过时 `steamdeck_stable`）；在 Steam 电源菜单点“切换到桌面”（调用 `steamos-session-select`）或执行 `rp6-session-select desktop` 即可无缝返回桌面（还原为 `xbox-elite`）。`rp6-gamescope.yaml` 会把 RP6 实体彩色任天堂面键（右 A 红、下 B 黄、上 X 蓝、左 Y 绿）对齐至 `deck-uhid` 的 `a`/`b`/`x`/`y`，使 Steam 关闭“使用任天堂按键布局”时下方提示显示 `A 選擇 B 返回`，并保留原生 Quick Access（`...`）、`Select`（视图键）、`L4`/`R4` 与 `RightStick`（R3）。同时部署 `rp6-wifi-unpin-mac`（NM systemd drop-in + dispatcher + `22-rp6-wifi-mac.conf`），防止 Steam 的 `UpgradeInterfaceNameBoundActiveConnection` 将 Wi-Fi 配置锁定在 WCN7850 每次开机变动的随机 MAC 并关闭 `ath12k` 扫描 MAC 随机化。性能内嵌界面改以 `mangohud-rp6`（`pkgbuilds/mangohud-rp6/` + `patches/mangohud/` 共 10 份补丁）取代原版 `mangohud`，使 `mangoapp` 正确显示 Adreno `msm_dpu` GPU 负载／温度／devfreq 频率（`3d00000.gpu`）、`drm-resident-memory` VRAM 与 `qcom-battmgr-bat` 电量／功耗（`current_now * voltage_now`）／剩余时间（`time_to_empty_avg`），隐藏 SM8550 未暴露的独立 CPU／GPU 功耗字段，并将 HUD 重绘节流至 20 Hz 以避免重复渲染与 X11 轮询。自定义参数（如 `ORIENTATION`、`REFRESH_RATE`、`FAN_MODE`）可写入 `~/.config/rp6/gamescope-session.conf`。
- **RP6 Power Control（`27-phase5-decky-power-control.sh`）**：Decky Loader 插件（`decky/rp6-power-control/`），共用底层 `rp6-power-mode` CLI 与开机还原服务 `rp6-power-restore.service`。提供四档 SM8550 性能（`eco`／`balanced`／`performance`／`max`，同步控制 CPU `policy0/3/7`、GPU `3d00000.gpu` 与联动风扇）、独立风扇覆写（`follow`／`quiet`／`balanced`／`performance`／`auto`）、每游戏独立档位自动切换、实时 CPU／GPU／风扇／电池状态，配置持久化于 `/var/lib/rp6/power-mode.json`。
- **`rp6-gaming-mode`**：留在桌面内一键打开 **Steam Big Picture**、**RetroArch** 或 **PPSSPP**，自动隐藏屏幕键盘、切为 `RP6 Nintendo Gamepad` 手柄模式并开启 `balanced` 风扇曲线；结束后（或执行 `rp6-gaming-mode desktop`）自动还原原本的输入与风扇模式。
- **`rp6-ui-scale`**：免重登即时切换 `DSI-1` 缩放倍率 `1.5×`（`1280×720`）↔ `2.0×`（`960×540`）。
- **关屏幕与自动切换风扇（`rp6-screen-off`）**：短按**电源键**（`XF86PowerOff`）、按 **`SUPER + ALT + O`** 或点击 Dock 图标即可关闭屏幕并保持系统唤醒，同时自动切换为 `quiet` 静音风扇（`--fan-mode quiet`），唤醒时自动恢复 `balanced`（`--wake-fan-mode balanced`，含 `1.5 秒` 防误触冷却）。
- **闲置自动关屏幕（`shell.json`）**：`rp6.launcher` 会监听 `~/.config/omarchy/shell.json` 中的 `idle.screenOff`（秒数，例如 `600` = 10 分钟），闲置时自动调用 `rp6-screen-off` 而不进入休眠；Steam 游戏窗口（`^steam_app_.*`）处于焦点时通过 `idle_inhibit = "focus"` 自动抑制闲置。
- **Omarchy 系统界面语言**：`04-build-sd-image.sh` 会将 `/etc/locale.conf` 设为 `zh_TW.UTF-8`，`18-phase3-omarchy-polish.sh` 在尚未设置时会自动用 `omarchy-language seed zh-TW` 预填繁体中文界面。已有系统或想随时切换语言，执行 `omarchy language zh-TW`（或 `omarchy language zh-CN`／`omarchy language en`／`omarchy language list`）即可。

### Steam／Proton 游玩注意事项

- **已测试游戏名单（`24 / 24` 验证通过）**：完整 Proton ARM64 与 FEX Linux 游戏兼容性列表见 [docs/tested-games.zh-CN.md](docs/tested-games.zh-CN.md)（应用全局 `STEAM_COMPAT_GRAPHICS_PROVIDER` 与 `~/.steam/sdk{64,32}` 后有 22 款可直接启动；*Into the Breach* 需强制指定 `Steam Linux Runtime 3.0 (sniper)`，*Hades II* 需加 `VKD3D_FEATURE_LEVEL=12_1 %command%`）。
- **建议从 Big Picture 启动（`rp6-gaming-mode steam`）**：`configs/omarchy-hypr/looknfeel.lua` 会将 `^steam_app_.*` 窗口设为浮动居中以避免固定比例引擎闪烁，并对 `^Steam Big Picture (Mode|模式)$` 设置 `tile = true`、`fullscreen = true` 与 `hl.on("window.active", ...)` 自动拉回全屏，避免退出游戏后 Big Picture 掉成超大浮动窗口卡出屏幕外（需要时按**右摇杆下压**／`Super+Shift+G` 可随时切换手柄／桌面模式）。若从桌面模式直接打开，顶部栏会遮住最上方约 43 px，需手动切全屏。
- **手柄与 Steam Input**：`rp6-gaming-mode` 会将 InputPlumber 切为 `RP6 Nintendo Gamepad`（Xbox 手柄）。采用 Steam Input 直通设置的游戏在刚进入时可能先显示键盘提示，按任意手柄键通常会自动切换；若游戏不识别直通输入，可在 Steam 游戏属性中改开“启用 Steam 输入”。
- **首次启动与大更新后 shader 预热**：`04-build-sd-image.sh` 与 `21-phase4-steam-fex.sh` 已会同时生成 `en_US.UTF-8` 与 `zh_TW.UTF-8`，避免 `SteamLinuxRuntime_4-arm64` 每次启动额外花 3–5 秒跑 `pv-locale-gen`（容器启动缩短至约 0.7 秒）。但游戏首次启动或大更新后，仍会有 Proton prefix 创建与引擎 shader 预编译（例如 Godot 的《群侠传：幸存者》会先显示约 10–15 秒纯灰画面，再花 20–35 秒编译 138 个 shader；完成后重开约 7 秒即可稳定 60 FPS 进画面），看到灰画面请稍候勿提前关闭。
- **保留本机 `looknfeel.lua` 覆盖提醒**：重跑 `scripts/21-phase4-steam-fex.sh` 会以 `configs/omarchy-hypr/looknfeel.lua` 整文件覆盖 `~/.config/hypr/looknfeel.lua`。若真机有额外配置文件内容（例如 `cursor = { no_hardware_cursors = true }`），重跑前请先备份或合入仓库。

### Decky Loader 与 RP6 Agent Doctor（AI 游戏调试插件）

- **安装与部署**：插件源码独立维护于 [tern/decky-agent-doctor](https://github.com/tern/decky-agent-doctor)。执行 `./scripts/25-phase4-decky-agent-doctor.sh --host rp6` 会安装原生 ARM64 版 Decky Loader `v4.0.0`、启用 Steam CEF 远程调试与 `plugin_loader.service`，并优先使用相邻的 `../decky-agent-doctor`（否则自动 clone 到 `build/decky-agent-doctor`）后构建部署（可用 `--plugin-dir <path>` 指定目录，或加 `--skip-build` 跳过前端构建）。
- **游戏内 QAM 使用流程**：在 Steam Big Picture 按下 Guide 键打开快速访问菜单（QAM）→ 切换至 Decky 分页 → 打开 **RP6 Agent Doctor** → 选择游戏与本地 AI Agent（`auto` 默认优先使用 `codex`，也会检测 `grok` 与 `agy`），可视需要开启 `PROTON_LOG`，输入症状后开始诊断。后端会收集 Steam／Proton／引擎日志、locale／Vulkan／journal／coredump 信息以及映射中的 Hyprland 窗口标题（可捕获 Wine 错误弹窗），并提供一键修复动作（例如通过 `SteamClient.Apps.SetAppLaunchOptions` 更新启动选项并自动备份还原，或清除 Shader 缓存）。
- **实测备注**：已在《群侠传：幸存者》（`4957110`）注入 `WINEDLLOVERRIDES=opengl32=d`（复现 `Unable to initialize video driver` 卡死）进行端到端测试 — `codex` 约 18 秒即精准指出根因，应用建议的启动选项修复后以 Freedreno FD740 OpenGL 4.6 正常启动。注：`grok` 在完整诊断数据量下可能触发 120 秒超时；`agy` 需先在交互式终端完成登录。

| Decky QAM 入口 | RP6 Agent Doctor 面板（繁体中文界面） |
|---|---|
| <img src="docs/images/rp6-decky-qam.png" width="440" alt="Steam Big Picture Decky QAM 分页中的 RP6 Agent Doctor"> | <img src="docs/images/rp6-decky-doctor-panel.png" width="440" alt="Steam Big Picture 内的 RP6 Agent Doctor 插件面板"> |

### RP6 Power Control（四档性能 Decky 插件）

- **安装与部署**：插件源码整合于 [decky/rp6-power-control/](decky/rp6-power-control/README.zh-TW.md)（完整 SM8550 频率对照与 CLI 用法详见插件说明）。执行 `./scripts/27-phase5-decky-power-control.sh --host rp6` 即可构建并部署插件、共用 `rp6-power-mode` CLI 与 `rp6-power-restore.service`。
- **游戏内 QAM 操作**：打开快速访问菜单 → Decky 分页 → **RP6 Power Control**，可通过四段滑块切换 **省电**（`1459/1785/1843` + GPU `475 MHz`）／**平衡**（`1555/2054/2092` + GPU `615 MHz`）／**效能**（`1785/2323/2476` + GPU `680 MHz`）／**极限**（`2016/2803/3187` + GPU `680 MHz performance`），独立覆写风扇模式（`follow`／`quiet`／`balanced`／`performance`／`auto`）、切换**每款游戏独立配置**，并实时查看 CPU／GPU／风扇／电池状态（每 2 秒更新）。

| Decky QAM 入口 | RP6 Power Control 面板（繁体中文界面） |
|---|---|
| <img src="docs/images/rp6-decky-power-qam.png" width="440" alt="Steam Big Picture Decky QAM 分页中的 RP6 Power Control"> | <img src="docs/images/rp6-decky-power-panel.png" width="440" alt="RP6 Power Control 插件面板：四档性能滑块、风扇覆写与实时硬件状态"> |

<p align="center">
  <img src="docs/images/rp6-launcher.png" width="760" alt="RP6 大图标掌机启动器">
</p>

| `1.5×` 缩放（`1280×720` — 信息量较多） | `2.0×` 缩放（`960×540` — 掌机文字较大） |
|---|---|
| <img src="docs/images/rp6-agent-scale-15x.png" width="440" alt="RP6 1.5x 缩放下开启 Agent 窗口真机截图"> | <img src="docs/images/rp6-agent-scale-2x.png" width="440" alt="RP6 2.0x 缩放下开启 Agent 窗口真机截图"> |

## 屏幕键盘（Squeekboard + Fcitx5）

- **三种输入法循环与触控选字栏**：点击操作栏 `IME` 键或底部地球键（`rp6-ime-toggle` + `fcitx5`），可在 **英文（US）** → **大千注音（`fcitx5-rime` `bopomofo_tw`，即时自动选字与一键上字）** → **行列30（`fcitx5-array`）** 之间循环，并同时提供标准与 `terminal/` 布局。`rp6-ime-candidates`（`gtk-layer-shell` Kimpanel）会在键盘正上方停靠大按钮触控选字栏与 `◀`/`▶` 翻页键，点击不会抢走焦点。
- **双手分栏（默认）与居中切换**：双手模式将左右键区贴齐屏幕两侧（`1280×270` 内以 `470 + 320 空白间距 + 470` 排列），方便双手握持掌机时用拇指输入；点击操作栏 **`置中` / `雙手`**（`rp6-osk-layout`）即可在三种输入法下免重启即时切换。
- **自动跟随 Omarchy 主题**：`rp6-keyboard-theme`（含 `theme-set.d` hook）会按当前 `colors.toml` 与等宽字体自动生成样式。操作栏改用限定于 `hl-virtual-keyboard-squeekboard` 的 `F8`–`F12`（均位于 `keymap_idx = 0`），避免 Hyprland + `fcitx5` 缓存错误的 XKB keymap。

| 输入法 | 双手分栏（默认） | 居中模式 |
|---|---|---|
| **英文（US）** | <img src="docs/images/rp6-osk-split-en.png" width="440" alt="英文双手分栏屏幕键盘"> | <img src="docs/images/rp6-osk-center-en.png" width="440" alt="英文居中屏幕键盘"> |
| **大千注音** | <img src="docs/images/rp6-osk-split-zhuyin.png" width="440" alt="注音双手分栏屏幕键盘"> | <img src="docs/images/rp6-osk-center-zhuyin.png" width="440" alt="注音居中屏幕键盘"> |
| **行列30** | <img src="docs/images/rp6-osk-split-array.png" width="440" alt="行列30双手分栏屏幕键盘"> | <img src="docs/images/rp6-osk-center-array.png" width="440" alt="行列30居中屏幕键盘"> |

| 注音触控选字栏（Rime `bopomofo_tw`） | 行列30 触控选字栏（`fcitx5-array`） |
|---|---|
| <img src="docs/images/rp6-osk-candidates-zhuyin.png" width="440" alt="注音触控选字栏显示你好与相关候选词"> | <img src="docs/images/rp6-osk-candidates-array.png" width="440" alt="行列30触控选字栏显示温与渭"> |

## 中文语音听写与朗读

完整调研报告：[docs/rp6-zh-voice-io-report.html](docs/rp6-zh-voice-io-report.html)

- **语音听写／STT（`rp6-voice-input` + `voxtype-bin 1.4.0`）**：在桌面模式按住右上方 **`Start`** 键（InputPlumber 输出 `KeyF14` → XKB `XF86Launch5`），或按 `SUPER + SHIFT + V` 切换。采用纯 CPU `SenseVoiceSmall-Q8_0.gguf`（`neon-i8mm`，不开 Vulkan；显式设置 `architecture = "sensevoice"`），开始录音时自动停止播放中的 TTS 并收起 Squeekboard；识别后经 `rp6-voice-postprocess` 剥除 `<|...|>` 标签并执行单次 `opencc -c s2twp.json`，最后走剪贴板通用粘贴并自动还原。Gamepad 模式保留原游戏 `Start` 键。
- **语音朗读／TTS（`rp6-tts`）**：划选或复制文字后按 `SUPER + SHIFT + R`（或从 App Grid 启动「朗读选取文字」），再按一次即可立即停止。在线优先使用 `edge-tts >= 7.4.3` 台湾腔（`zh-TW-HsiaoChenNeural`、备选 `zh-TW-YunJheNeural` → `mpv`），失败或断网时自动降级至离线 `sherpa-onnx v2.0.4` + `matcha-icefall-zh-baker` + `vocos-22khz-univ.onnx`（→ `pw-play`）。
- **可选风扇降噪**：`overlay/etc/pipewire/pipewire.conf.d/90-rp6-rnnoise.conf` 新增 48 kHz **`RNNoise Denoiser Microphone`**（`rp6_rnnoise_source`），不改动原本默认麦克风源。

<p align="center">
  <img src="docs/images/rp6-voice-dictation.png" width="760" alt="RP6 在 Agent 窗口上进行语音输入录音的真机截图">
</p>

在桌面模式（`2.0×` 缩放）按住右上方 **`Start`** 键进行语音听写时的真机画面，Agent 窗口上方会同步显示 `Recording Started` 通知与底部的 Voxtype Quickshell 录音 OSD（`gguf · SenseVoiceSmall-Q8_0.gguf`）。

## 架构与内核补丁

- **Userspace 基础**：干净 `pacstrap` + Omarchy 官方 aarch64（`edge`）软件源
  - `[omarchy]`：`https://pkgs.omarchy.org/edge/$arch`
  - `[core]`/`[extra]`/`[alarm]`/`[aur]`：`https://arm-mirror.omarchy.org/$arch/$repo`
- **Kernel**：`RetroidPocket/linux`（`retroidpocket/v7.3`）叠加 `configs/kernel-rp6.fragment` 与 `patches/kernel/` 内的 **11 份已验证补丁**（由 `scripts/02-build-kernel.sh` 自动幂等应用）：
  1. `0001-iommu-arm-smmu-qcom-add-sm8550-mdss-identity-domain.patch` — 加入 `qcom,sm8550-mdss` identity domain，避免 MDSS IOMMU context fault
  2. `0002-clk-qcom-dispcc-sm8550-enable-parent-for-mdp-rcg.patch` — 为 `disp_cc_mdss_mdp_clk_src` 启用 `CLK_OPS_PARENT_ENABLE`
  3. `0003-drm-msm-dpu-reset-dsc-cmn-main-cnf-on-disable.patch` — 停用 DSC 1.2 时清除 `DSC_CMN_MAIN_CNF`
  4. `0004-drm-msm-dsi-reparent-byte-pixel-src-to-xo-on-disable.patch` — DSI 关闭时将 byte/pixel 时钟源切回 XO
  5. `0005-drm-msm-dsi-phy-7nm-init-pll-system-muxes-on-enable.patch` — 修复 Linux 7.3 回归（`cb55f39bf7b1`），在启用 PLL 时初始化 `REG_DSI_7nm_PHY_PLL_SYSTEM_MUXES`
  6. `0006-drm-panel-vtdr6130-align-rp6-init-with-armada.patch` — 对齐 Armada 的 Visionox VTDR6130 初始化序列与延迟
  7. `0007-arm64-dts-qcom-rp6-add-back-paddle-keys.patch` — 比照 Armada OS，把 M1/M2 做成 gpio-keys
  8. `0008-drm-msm-avoid-fault-coredump-deadlock-during-recovery.patch` — 修复 `recover_worker()` 与 `adreno_fault_handler()` 在 `gpu->lock`／`fault_coredump_done` 上的 AB-BA 死锁
  9. `0009-drm-msm-free-crash-state-asynchronously.patch` — 将 `msm_gpu_crashstate_put()` 延后至 `system_dfl_wq` 异步执行，避免 `dev_coredumpm()` 触发 `gpu->lock` 递归死锁
  10. `0010-HID-uhid-read-the-output-queue-under-qlock.patch` — 使用 `uhid->qlock` 保护 `uhid->outq[uhid->tail]` 读取，修复 SM8550 ARM64 使用 `deck-uhid` 时的 NULL dereference oops
  11. `0011-HID-steam-support-the-InputPlumber-steam-deck.patch` — 让 `hid-steam` 绑定 InputPlumber 虚拟 Steam Deck ID（`28de:12f0`）
  - `qcs8550-retroidpocket-rp6.dts` 的面板电源仍不加 `regulator-boot-on`，冷启动一样会完整断电重置面板。0007 只加上背面按键的 gpio-keys。
- **音频**：`RetroidPocket/audioreach-topology`（`retroidpocket/v1.0.5`）编译 `SM8550-RetroidPocket-I2S-tplg.bin` + `RetroidPocket/alsa-ucm-conf`（`retroidpocket/v1.2.16`）的 SM8550 RetroidPocket UCM2 配置；配合 `/etc/modules-load.d/rp6-audio.conf` 加载 `snd-soc-aw88166`。
- **Omarchy 启动保护**：屏蔽 `/etc/pacman.d/hooks/90-omarchy-boot-splash.hook` 与 `91-omarchy-initcpio-rebuild.hook` 至 `/dev/null`，并以 `overlay/etc/mkinitcpio.conf.d/zz-rp6-hooks.conf` 锁定 `HOOKS` 与 `COMPRESSION="zstd"`，避免覆盖 RP6 GRUB／initramfs。

## 目录结构

```text
omarchy-rp6/
├── .github/workflows/lint.yml         # 脚本、配置、PKGBUILD 与固件防护 CI 检查
├── docs/
│   ├── AGY-HANDOFF*.md                # 真机验收记录与开发交接（英／繁／简）
│   ├── omarchy-rp6-porting-plan*.md   # 完整移植规划书（英／繁／简）
│   ├── rp6-live-probe.txt             # 原厂／Armada OS 只读探测记录
│   ├── rp6-zh-voice-io-report.html    # 中文语音读写（STT／TTS）技术调研报告
│   ├── tested-games*.md               # 已测试 Steam 游戏兼容性名单（英／繁／简）
│   └── images/                        # rp6-omarchy.png、rp6-launcher.png、rp6-agent-scale-{15x,2x}.png、rp6-voice-dictation.png、rp6-decky-{qam,doctor-panel,power-qam,power-panel}.png、rp6-osk-{split,center}-{en,zhuyin,array}.png 与 rp6-osk-candidates-{zhuyin,array}.png
├── configs/
│   ├── grub-rp6.cfg                   # 无损 UEFI GRUB 配置（含 Safe Debug）
│   ├── hyprland-rp6.lua               # Phase 2 独立 Hyprland 0.57+ Lua 配置
│   ├── kernel-rp6.fragment            # RP6 / QCS8550 Kconfig 增补片段
│   ├── mkinitcpio-rp6.conf            # initramfs 必备模块
│   ├── pacman-rp6-edge.conf           # Omarchy aarch64 edge 软件源配置
│   ├── omarchy-hypr/                  # Omarchy 4.6.3 掌机覆写（monitors/input/looknfeel/autostart/bindings.lua）
│   └── polkit/                        # Polkit 规则（不放 overlay 以保留 0750 root:polkitd）
│       ├── 50-rp6-inputplumber.rules  # 授权 wheel/input 调用 InputPlumber LoadProfilePath 与 SetTargetDevices
│       ├── 50-rp6-networkmanager.rules # 授权 wheel 管理 NetworkManager
│       └── 50-rp6-suspend.rules        # 授权 wheel 执行 systemd 休眠
├── decky/
│   └── rp6-power-control/             # Decky 插件：四档性能、风扇覆写与每游戏独立配置
├── overlay/
│   ├── etc/NetworkManager/
│   │   ├── conf.d/22-rp6-wifi-mac.conf # 关闭 ath12k 扫描 MAC 随机化并设 dhcp-timeout=10
│   │   └── dispatcher.d/10-rp6-wifi-unpin-mac # Wi-Fi 连上后清除 Steam 锁定的随机 MAC
│   ├── etc/environment.d/
│   │   ├── 20-rp6-mesa-cache.conf    # 将 Mesa Turnip/Freedreno shader cache 扩增至 8G
│   │   └── 60-rp6-fex.conf           # 指向 RP6 FEX Turnip Graphics Provider
│   ├── etc/gamemode.ini              # 安全 GameMode 配置（仅调整 renice/ioprio，不覆写 rp6-power-mode）
│   ├── etc/greetd/
│   │   ├── config.toml                # greetd 自动登录模板（由脚本填充实际账号）
│   │   └── config-gamescope.toml      # Phase 5 Gamescope/桌面双会话模板
│   ├── etc/inputplumber/              # RP6 设备定义与桌面／手柄／Gamescope 配置
│   ├── etc/mkinitcpio.conf.d/zz-rp6-hooks.conf
│   ├── etc/modprobe.d/rp6-hid-steam.conf # 为虚拟 deck-uhid 停用 hid-steam lizard mode
│   ├── etc/modules-load.d/
│   │   ├── rp6-audio.conf
│   │   └── rp6-gaming.conf           # 加载内核 ntsync 模块（Proton/Wine 10+）
│   ├── etc/nftables.d/rp6-mirror-only.nft # 限制 wayvnc TCP/5900 仅开放 USB-C 与 Tailscale
│   ├── etc/pipewire/
│   │   ├── pipewire.conf.d/90-rp6-rnnoise.conf # 可选 48 kHz RNNoise 虚拟麦克风源
│   │   └── pipewire-pulse.conf.d/99-rp6-gaming-buffers.conf # 游戏防爆音 PulseAudio 缓冲底限
│   ├── etc/sudoers.d/50-rp6-session-restart # 授权 wheel 调用 rp6-session-restart 切换会话
│   ├── etc/sysctl.d/99-rp6-zram.conf  # zram VM 调优（swappiness=180、page-cluster=0）
│   ├── etc/systemd/journald.conf.d/50-rp6-size.conf # 限制日志 64M / 14day 保护 microSD
│   ├── etc/systemd/sleep.conf.d/10-rp6-s2idle.conf
│   ├── etc/systemd/system/
│   │   ├── NetworkManager.service.d/rp6-wifi-unpin-mac.conf # NM 启动前清除旧 Wi-Fi MAC 锁定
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
│   │   ├── 60-rp6-io-scheduler.rules # microSD Kyber 调度与 2048 KB read_ahead（跳过 UFS）
│   │   ├── 60-rp6-ntsync.rules       # 允许普通用户游戏访问 /dev/ntsync
│   │   ├── 70-rp6-deck-uhid.rules     # 授予 28de:12f0 hidraw 的 input/uaccess 权限
│   │   ├── 90-rp6-backlight.rules
│   │   ├── 90-rp6-iio.rules
│   │   └── 99-rp6-gamepad.rules
│   ├── usr/lib/systemd/system-sleep/
│   │   ├── rp6-rgb-sleep              # s2idle 休眠前熄灭摇杆灯环并于唤醒后还原
│   │   └── rp6-s2idle-cpuidle         # s2idle 休眠／唤醒期间暂停 cpuidle state1
│   ├── usr/local/bin/                 # 掌机工具（rp6-backlight、rp6-fan-mode、rp6-fan-status、rp6-gamescope-session、rp6-ime-*、rp6-input-mode、rp6-keyboard-theme、rp6-mirror、rp6-osk-*、rp6-power-mode、rp6-powerbuttond、rp6-rgb、rp6-screen-off、rp6-session-*、rp6-tts、rp6-voice-*、steamos-session-select）
│   ├── usr/local/sbin/
│   │   ├── rp6-bt-bdaddr.sh           # 为 WCN7850 hci0 生成固定本地管理 BD_ADDR（含重试）
│   │   ├── rp6-fand                   # PWM 风扇曲线守护进程（3°C 迟滞与安全释放）
│   │   ├── rp6-fex-mesa-setup         # 挂载 FEX x86_64/i686 Turnip + Freedreno overlay
│   │   ├── rp6-session-restart        # 安全停止 greetd、等待 compositor 释放 DRM 后重启
│   │   ├── rp6-usb-gadget.sh          # 建立 USB-C ECM debug 接口（172.16.42.1/24）
│   │   └── rp6-wifi-unpin-mac         # 移除 NM Wi-Fi 配置的 WCN7850 随机开机 MAC 锁定
│   └── usr/local/share/
│       ├── applications/              # rp6-gamescope-mode.desktop、rp6-screen-off.desktop、rp6-tts.desktop
│       ├── icons/rp6-screen-off.svg
│       └── rp6/                       # 主题 hook、Rime 注音配置、Voxtype 模板与 12 份 Squeekboard 布局
├── patches/
│   ├── kernel/                        # 11 份 RP6 真机验证内核补丁
│   └── mangohud/                      # 10 份 MangoHud 0.8.4 补丁（Adreno msm_dpu、VRAM、qcom-battmgr-bat 与 20 Hz 重绘节流）
├── pkgbuilds/
│   ├── linux-omarchy-rp6/             # PKGBUILD + kernel-rp6.fragment 与 patches/kernel/* 符号链接
│   ├── mangohud-rp6/                  # PKGBUILD + patches/mangohud/* 符号链接
│   └── rp6-audio-config/PKGBUILD
└── scripts/
    ├── 00-probe-rp6.sh                # 只读探测运行中的 Armada OS（ssh rp6）
    ├── 01-extract-firmware.sh         # 提取专有固件并写入 SHA256SUMS
    ├── 02-build-kernel.sh             # 应用补丁并交叉编译 kernel、modules 与 rp6.dtb
    ├── 03-build-audio.sh              # 编译 AudioReach topology + UCM2
    ├── 04-build-sd-image.sh           # pacstrap + qemu-aarch64-static 产出 microSD .img
    ├── 05-flash-sd.sh                 # 含防误操作确认的安全刷写脚本
    ├── 06-sync-sd-boot.sh             # 离线同步 microSD 启动文件（辅助工具）
    ├── 07-rebuild-and-sync-sd.sh      # 重建内核并离线同步 microSD（辅助工具）
    ├── 09-usb-ssh-rp6.sh              # 配置主机 USB-C ECM（172.16.42.2/24）并连接 SSH
    ├── 11-finalize-rp6-phase1.sh      # Phase 1 清理临时诊断并更新 GRUB/DTB
    ├── 12-phase2-bootstrap.sh         # 同步时间、连接 Wi-Fi 7、启用 Omarchy edge 并安装 Hyprland
    ├── 13-phase2-launch-hyprland.sh   # 通过 systemd-run 在 tty1 启动/停止 Hyprland 测试
    ├── 14-phase2-test-input.sh        # evtest 验证触控／手柄原始事件
    ├── 15-phase3-audio-bt.sh          # 加载/持久化 aw88166、安装 PipeWire/WirePlumber/BlueZ
    ├── 16-phase3-bt-polish.sh         # 安装 rtkit/upower、部署 rp6-bt-bdaddr 与音量亮度键
    ├── 17-phase3-omarchy-desktop.sh   # 保护启动 hook、安装完整 Omarchy 4.6.3 与 greetd
    ├── 18-phase3-omarchy-polish.sh    # 补齐/验证运行期软件包、polkit、migration baseline 与重启验证
    ├── 19-phase4-expand-rootfs.sh     # 在线安全扩容 microSD OMARCHY_ROOT 至完整容量
    ├── 20-phase4-handheld-ux.sh       # OSK、InputPlumber 桌面模式、s2idle 辅助与风扇状态
    ├── 21-phase4-steam-fex.sh         # 原生 4 KiB Steam + FEX-Emu（可选 RetroArch / PPSSPP）
    ├── 22-phase4-verify-peripherals.sh # DP Alt Mode、耳机／麦克风与 s2idle 检查
    ├── 23-mirror-rp6.sh                # 通过 USB-C 或 Tailscale 按需启用 wayvnc 镜像
    ├── 24-phase4-voice-io.sh           # 中文语音读写（voxtype SenseVoice、rp6-tts、RNNoise）
    ├── 25-phase4-decky-agent-doctor.sh # 安装 Decky Loader v4.0.0 ARM64 并部署 RP6 Agent Doctor 插件
    ├── 26-phase5-gamescope-session.sh # 部署独立 DRM Gamescope 游戏模式双会话切换
    ├── 27-phase5-decky-power-control.sh # 构建并部署 RP6 Power Control Decky 插件与 rp6-power-mode/rp6-rgb
    └── 28-phase5-gaming-polish.sh     # 部署 NTSync、shader cache、Pulse 缓冲、gamemode、电源键守护进程与 RGB
```

## 前置依赖（x86_64 Arch / Omarchy 开发机）

```bash
sudo pacman -S --needed bc arch-install-scripts qemu-user-static cmake alsa-utils m4 dtc pahole flex bison openssl parted dosfstools btrfs-progs
```

交叉编译器需提供 `aarch64-linux-gnu-gcc`（例如 Arch 的 `aarch64-linux-gnu-gcc` 或 Arm GNU Toolchain）。

## 完整构建与部署流程

> 所有连接脚本默认以当前开发机用户 `$USER` 作为 RP6 账号；若 RP6 上使用不同账号，请在命令前加上 `RP6_USER=<username>`。

### Phase 1：构建与刷写可启动 microSD 镜像

确认 `ssh rp6` 可免密码连上原厂／Armada OS 后执行：

```bash
# 1. 只读探测并更新 docs/rp6-live-probe.txt
./scripts/00-probe-rp6.sh

# 2. 从真机提取专有固件至 firmware-staging/
./scripts/01-extract-firmware.sh --from-ssh rp6

# 3. 编译 AudioReach 拓扑与 UCM2
./scripts/03-build-audio.sh

# 4. 交叉编译 kernel、modules 与 qcs8550-retroidpocket-rp6.dtb
./scripts/02-build-kernel.sh

# 5. 构建 Phase 1 microSD 镜像（默认 ext4，需要 Btrfs 可加 --fs btrfs）
#    --setup-user 会写入 ~/.ssh/id_ed25519.pub 并交互设置账号密码（可配合 --user <name>）
./scripts/04-build-sd-image.sh --setup-user

# 6. 先用 lsblk 确认目标 microSD 设备，再安全刷写
./scripts/05-flash-sd.sh build/omarchy-rp6-phase1.img /dev/sdX
```

将 microSD 插回 RP6，按住 `VOL−` 进入原厂 UEFI 菜单并从 microSD 启动。

### Phase 2–5：在真机部署完整 Omarchy 4.6.3 桌面、扩容与游戏模式

通过 USB-C 连接开发机与 RP6（`172.16.42.1`）后依次执行：

```bash
# Phase 2：时间同步、Wi-Fi 7 连接、Omarchy edge repo 与 Hyprland
./scripts/12-phase2-bootstrap.sh

# Phase 3A：AudioReach/aw88166 双扬声器、PipeWire、Bluetooth 5.4、rtkit 与 upower
./scripts/15-phase3-audio-bt.sh
./scripts/16-phase3-bt-polish.sh

# Phase 3B：完整原生 Omarchy 4.6.3、greetd 自动登录、运行期软件包与启动保护
./scripts/17-phase3-omarchy-desktop.sh
./scripts/18-phase3-omarchy-polish.sh --reboot

# Phase 4A：在线扩容 microSD OMARCHY_ROOT 至完整容量（支持 --dry-run 与 --host <ip>）
./scripts/19-phase4-expand-rootfs.sh

# Phase 4B–5 已部署在这台机器上。尚未完成：调整风扇曲线
# 以及 DP／耳机检查。
# ./scripts/20-phase4-handheld-ux.sh
# ./scripts/21-phase4-steam-fex.sh
# ./scripts/22-phase4-verify-peripherals.sh --host <wifi-ip>
# ./scripts/24-phase4-voice-io.sh --host rp6
# ./scripts/25-phase4-decky-agent-doctor.sh --host rp6
# ./scripts/26-phase5-gamescope-session.sh --host rp6
```

## 重要安全提示与致谢

- **禁止写入内部存储**：RP6 尚无公开 QFIL/EDL 救砖包；请勿写入内部 UFS、`abl_a` 或 `abl_b`。
- **不含专有固件**：`firmware-staging/`、`build/`、`repo/` 与 `*.mbn`/`*.bin`/`*.tlv`/`*.fw`/`*.tplg`/`*.img` 均已列入 `.gitignore`，请务必自行从设备提取。
- **切勿公开分享个性化镜像**：使用 `--setup-user` 生成的 `.img` 会包含您的 SSH 公钥与密码哈希。
- **致谢**：[Omarchy](https://github.com/omacom/omarchy)、[RetroidPocket](https://github.com/RetroidPocket)、Armada OS / ROCKNIX 社区与 Arch Linux ARM。

## 许可证

本仓库的脚本、配置文件、PKGBUILDs 与文档采用 [MIT License](LICENSE)；`patches/kernel/` 内的内核补丁依 Linux 内核采用 GPL-2.0 许可。所引用的上游项目与专有固件仍适用其各自的许可条款。
