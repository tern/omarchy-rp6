# 已测试游戏名单｜Omarchy on Retroid Pocket 6

[English](tested-games.md) | [繁體中文](tested-games.zh-TW.md) | **简体中文**

最后测试日期：**2026-12-31** — 当前已安装的 **24 / 24** 款 Steam 游戏均可在 Retroid Pocket 6 上正常启动（应用全局 RP6 FEX 前置修复后有 **22 款**可直接启动，另 **2 款**需单游戏手动调整）。

## 测试环境

| 项目 | 版本 / 规格 |
|---|---|
| 设备 | Retroid Pocket 6（`QCS8550` / Adreno 740，`aarch64`，4 KiB 页面） |
| 系统 / 内核 | Omarchy `4.6.3`、`7.3.0-omarchy-rp6+`、Hyprland `0.57+` |
| 图形驱动 | Mesa Turnip / Freedreno `26.3.2`–`26.3.3`（`FD740`） |
| Steam / Runtime | 原生 ARM64 Steam、`Proton Experimental (ARM64)`、`Proton 11.0 (ARM64)`、`SteamLinuxRuntime_4-arm64` |
| x86 Linux 兼容层 | `FEX-Emu`（`fex-compat-tool`）+ `SteamLinuxRuntime_sniper` / `soldier`（`scout-on-soldier`） |

## 验证范围与状态说明

- **✅ 可游玩**：已完成实机游玩、PipeWire 音频与帧率验证。
- **✅ 启动验证通过**：窗口正常打开并持续存活 `≥ 8–15 秒`，无错误对话框（注：部分游戏在开窗 `8 秒` 截图时仍为纯黑初始加载画面，进程健康且 RSS 正常；尚未逐款压测实际游玩帧率与手柄细节）。
- **🔧 需手动调整**：需设置单游戏的 Steam 兼容性工具或启动参数后即可正常启动。

## 全局前置条件

以下设置已集成至 [scripts/21-phase4-steam-fex.sh](../scripts/21-phase4-steam-fex.sh) 与 [overlay/etc/environment.d/60-rp6-fex.conf](../overlay/etc/environment.d/60-rp6-fex.conf)（commit `639055b`）：

1. **在 `/etc/environment.d/60-rp6-fex.conf` 设置 `STEAM_COMPAT_GRAPHICS_PROVIDER=/usr/share/guestos/rp6-fex-mesa/graphics_provider.json`**：Steam 的 `fex-compat-tool` 仅读取此环境变量（会忽略 `AURORA_FEX_GRAPHICS_PROVIDER`），可修复 FEX 下的 x86-64 Linux 原生游戏（`413150`、`985890`、`1030300`、`1637320`、`1942280`）。
2. **创建 `~/.steam/sdk64` → `~/.local/share/Steam/linux64` 与 `~/.steam/sdk32` → `~/.local/share/Steam/linux32` symlinks**：ARM64 Steam 默认只创建 `~/.steam/sdkarm64`，补齐后可修复 x86-64 Linux 游戏（例如 *Astral Ascent* `1280930`）无法加载 `steamclient.so` 的问题。
3. **同时生成 `en_US.UTF-8` 与 `zh_TW.UTF-8` locale**：避免 `SteamLinuxRuntime_4-arm64` 每次启动额外花 3–5 秒运行 `pv-locale-gen`。

## 游戏测试清单（24 / 24）

| 游戏名称 | AppID | 运行层 / 兼容工具 | 状态 | 单游戏调整 | 开窗时间 / RSS 与备注 |
|---|---|---|---|---|---|
| Astral Ascent | `1280930` | Linux x86-64（`SteamLinuxRuntime_sniper` + FEX） | ✅ 启动验证通过 | 无（全局 symlink） | `26.4s` / `1473.2 MB`；已验证 `Loading...` 加载画面。依赖全局 `~/.steam/sdk64` symlink。 |
| Balatro | `2379780` | `Proton Experimental (ARM64)` | ✅ 启动验证通过 | 无 | `22.6s` / `564.9 MB`；首次启动会运行 `iscriptevaluator.exe`。 |
| BALL x PIT | `2062430` | `Proton Experimental (ARM64)` | ✅ 启动验证通过 | 无 | `26.5s` / `1274.4 MB`。 |
| BlazBlue Centralfiction | `586140` | `Proton Experimental (ARM64)` | ✅ 启动验证通过 | 无 | `20.5s` / `612.1 MB`。 |
| Brotato | `1942280` | Linux x86-64（`SteamLinuxRuntime_sniper` + FEX） | ✅ 启动验证通过 | 无（全局环境变量） | `12.3s` / `590.1 MB`；依赖全局 `STEAM_COMPAT_GRAPHICS_PROVIDER`。 |
| Dispatch | `2592160` | `Proton Experimental (ARM64)` | ✅ 启动验证通过 | 无 | `76.0s` / `1030.2 MB`；首次启动会运行 `iscriptevaluator.exe`。 |
| Dome Keeper | `1637320` | Linux x86-64（FEX） | ✅ 启动验证通过 | 无（全局环境变量） | `18.5s` / `761.0 MB`；依赖全局 `STEAM_COMPAT_GRAPHICS_PROVIDER`。 |
| GUILTY GEAR -STRIVE- | `1384160` | `Proton Experimental (ARM64)` | ✅ 启动验证通过 | 无 | `84.4s` / `1247.8 MB`；首次启动会运行 `iscriptevaluator.exe`；开窗 `8 秒` 截图为纯黑加载画面，无错误窗口。 |
| Guns, Gore & Cannoli | `322210` | `Proton Experimental (ARM64)` | ✅ 启动验证通过 | 无 | `24.6s` / `453.9 MB`。 |
| Guns, Gore and Cannoli 2 | `525510` | `Proton Experimental (ARM64)` | ✅ 启动验证通过 | 无 | `20.4s` / `517.8 MB`。 |
| Hades | `1145360` | `Proton Experimental (ARM64)` | ✅ 启动验证通过 | 无 | `16.2s` / `557.9 MB`；启动菜单请选 `DirectX - Default`；已验证红色月桂叶加载条。 |
| Hades II | `1145350` | `Proton Experimental (ARM64)` | 🔧 需手动调整 | `VKD3D_FEATURE_LEVEL=12_1 %command%` | `89.0s` / `957.1 MB`；已验证 Supergiant Games Logo 与进度条。详见下方说明。 |
| Hollow Knight | `367520` | `Proton 11.0 (ARM64)` | ✅ 启动验证通过 | 无 | `40.7s` / `705.1 MB`；开窗 `8 秒` 截图为纯黑加载画面，无错误窗口。 |
| Hollow Knight: Silksong | `1030300` | Linux x86-64（FEX） | ✅ 启动验证通过 | 无（全局环境变量） | `24.7s` / `832.0 MB`；依赖全局 `STEAM_COMPAT_GRAPHICS_PROVIDER`；开窗 `8 秒` 截图为纯黑加载画面，无错误窗口。 |
| Into the Breach | `590380` | Linux x86-64（`SteamLinuxRuntime_sniper` + FEX） | 🔧 需手动调整 | 强制兼容工具 → `Steam Linux Runtime 3.0 (sniper)` | `10.1s` / `328.9 MB`；已验证像素风 `LOADING` 进度条。详见下方说明。 |
| Nine Parchments | `471550` | `Proton Experimental (ARM64)` | ✅ 启动验证通过 | 无 | `66.7s` / `970.5 MB`；首次启动会运行 `iscriptevaluator.exe`；已验证启动美术图。 |
| Palworld | `1623730` | `Proton Experimental (ARM64)` | ✅ 启动验证通过 | 无 | `100.2s` / `1175.5 MB`；启动菜单请选默认（非 DX12）；开窗 `8 秒` 截图为纯黑 UE5 初始加载画面，无错误窗口。 |
| SHINOBI: Art of Vengeance | `2361770` | `Proton Experimental (ARM64)` | ✅ 启动验证通过 | 无 | `44.9s` / `1103.0 MB`；已验证右下角忍者加载图标。 |
| Sid Meier's Civilization VI | `289070` | Linux x86-64（FEX + `soldier`/`scout`） | ✅ 启动验证通过 | 无 | `22.3s` / `768.6 MB`；已验证 `LOADING, Please Wait...`。 |
| Stardew Valley | `413150` | Linux x86-64（FEX） | ✅ 启动验证通过 | 无（全局环境变量） | `36.9s` / `1077.3 MB`；依赖全局 `STEAM_COMPAT_GRAPHICS_PROVIDER`。 |
| Streets of Rage 4 | `985890` | Linux x86-64（FEX） | ✅ 启动验证通过 | 无（全局环境变量） | `16.4s` / `701.0 MB`；依赖全局 `STEAM_COMPAT_GRAPHICS_PROVIDER`；开窗 `8 秒` 截图为纯黑加载画面，无错误窗口。 |
| Tetris Effect: Connected | `1003590` | `Proton Experimental (ARM64)` | ✅ 启动验证通过 | 无 | `97.1s` / `1007.7 MB`；启动菜单请选默认（非 VR）；开窗 `8 秒` 为黑底窗口加载中，无错误窗口。 |
| Yield! Fall of Rome | `1561960` | `Proton Experimental (ARM64)` | ✅ 启动验证通过 | 无 | `8.2s` / `662.8 MB`；已验证白底淡入初始画面。 |
| 群侠传：幸存者 | `4957110` | `Proton Experimental (ARM64)` | ✅ 可游玩 | 无 | `10.2s` / `838.1 MB`；此前已实机验证 Freedreno FD740 OpenGL 4.6 稳定 60 FPS、PipeWire 48 kHz 音频与云存档。 |

## 单游戏修复说明与游玩提醒

### Into the Breach（`590380`）
- **症状**：启动后立即退出（`exit code 0`），没有出现窗口。
- **根因**：Steam 将 x86-64 Linux 的 `Breach` 可执行文件误映射为 `native`，未通过 `FEX-Emu` 包装运行。
- **修复方式**：在 Steam 游戏 **属性 → 兼容性** 勾选“强制使用特定 Steam Play 兼容性工具”，并选择 **`Steam Linux Runtime 3.0 (sniper)`**（`config.vdf` 对应名称为 `SteamLinuxRuntime_sniper`）。

### Hades II（`1145350`）
- **症状**：弹出小型乱码 `#32770` Wine 错误对话框，内存停留在约 `278 MB`。
- **根因**：`Hades2.exe` 仅使用 D3D12 渲染器；`vkd3d-proton` 在 Turnip Adreno 740（Mesa `26.3.3`）上拒绝功能级别 `0xc100` / `0xc000`，报告 `No available D3D12 adapter found`。
- **修复方式**：在 Steam 游戏 **属性 → 通用 → 启动选项** 填入：
  ```text
  VKD3D_FEATURE_LEVEL=12_1 %command%
  ```
  应用后即可正常进入 **Supergiant Games** Logo 与加载进度条（`957.1 MB` RSS）。

### 一般注意事项
- **耐心等待首次启动与 shader 预编译**：较大的 Proton／Unreal／D3D12 游戏（如 `471550`、`1003590`、`1145350`、`1384160`、`1623730`、`2592160`）常需 **60–110 秒** 运行 `iscriptevaluator.exe` 与着色器预热后才会开窗，请勿提前关闭。
- **多重启动选项提示**：包含 VR 或多渲染器选项的游戏（*Hades*、*Palworld*、*Tetris Effect: Connected*）会先弹出启动方式菜单，请选默认（非 VR／非 DX12）选项。
- **排查其他无法启动的游戏**：可直接使用独立维护的 Decky 调试插件 **RP6 Agent Doctor**（[tern/decky-agent-doctor](https://github.com/tern/decky-agent-doctor)），自动收集 Steam／Proton／引擎日志并交由本地 AI Agent（推荐 `codex`）诊断根因。
- **稳定性备注**：本轮测试前曾发生一次内核 `drm/msm` AB-BA GPU 死锁（`gpu-worker` 持有 `gpu->lock` 卡在 `a6xx_gmu_set_oob`，`irq/23-arm-smmu` 清空 `fault_coredump_done` 后等待 `gpu->lock`）；24 款测试期间未再发生 GPU 死锁或 OOM，且已于 `7.3.0-omarchy-rp6+ #6` 通过 [0008-drm-msm-avoid-fault-coredump-deadlock-during-recovery.patch](../patches/kernel/0008-drm-msm-avoid-fault-coredump-deadlock-during-recovery.patch) 与 [0009-drm-msm-free-crash-state-asynchronously.patch](../patches/kernel/0009-drm-msm-free-crash-state-asynchronously.patch) 从内核端根治并完成真机启动验证。
