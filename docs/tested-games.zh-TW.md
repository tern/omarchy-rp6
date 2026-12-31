# 已測試遊戲名單｜Omarchy on Retroid Pocket 6

[English](tested-games.md) | **繁體中文** | [简体中文](tested-games.zh-CN.md)

最後測試日期：**2026-12-31** — 目前已安裝的 **24 / 24** 款 Steam 遊戲皆可在 Retroid Pocket 6 上正常啟動（套用全域 RP6 FEX 前置修正後有 **22 款**可直接啟動，另 **2 款**需單一遊戲手動調整）。

## 測試環境

| 項目 | 版本 / 規格 |
|---|---|
| 裝置 | Retroid Pocket 6（`QCS8550` / Adreno 740，`aarch64`，4 KiB 頁面） |
| 系統 / 核心 | Omarchy `4.6.3`、`7.3.0-omarchy-rp6+`、Hyprland `0.57+` |
| 圖形驅動 | Mesa Turnip / Freedreno `26.3.2`–`26.3.3`（`FD740`） |
| Steam / Runtime | 原生 ARM64 Steam、`Proton Experimental (ARM64)`、`Proton 11.0 (ARM64)`、`SteamLinuxRuntime_4-arm64` |
| x86 Linux 相容層 | `FEX-Emu`（`fex-compat-tool`）+ `SteamLinuxRuntime_sniper` / `soldier`（`scout-on-soldier`） |

## 驗證範圍與狀態說明

- **✅ 可遊玩**：已完成實機遊玩、PipeWire 音訊與幀率驗證。
- **✅ 啟動驗證通過**：視窗正常開啟並持續存活 `≥ 8–15 秒`，無錯誤對話框（註：部分遊戲在開窗 `8 秒` 截圖時仍為純黑初始載入畫面，程序健康且 RSS 正常；尚未逐款進行實際遊玩幀率與手把細節壓測）。
- **🔧 需手動調整**：需設定單一遊戲的 Steam 相容性工具或啟動參數後即可正常啟動。

## 全域前置條件

以下設定已整合至 [scripts/21-phase4-steam-fex.sh](../scripts/21-phase4-steam-fex.sh) 與 [overlay/etc/environment.d/60-rp6-fex.conf](../overlay/etc/environment.d/60-rp6-fex.conf)（commit `639055b`）：

1. **在 `/etc/environment.d/60-rp6-fex.conf` 設定 `STEAM_COMPAT_GRAPHICS_PROVIDER=/usr/share/guestos/rp6-fex-mesa/graphics_provider.json`**：Steam 的 `fex-compat-tool` 僅讀取此環境變數（會忽略 `AURORA_FEX_GRAPHICS_PROVIDER`），可修復 FEX 下的 x86-64 Linux 原生遊戲（`413150`、`985890`、`1030300`、`1637320`、`1942280`）。
2. **建立 `~/.steam/sdk64` → `~/.local/share/Steam/linux64` 與 `~/.steam/sdk32` → `~/.local/share/Steam/linux32` symlinks**：ARM64 Steam 預設只建立 `~/.steam/sdkarm64`，補齊後可修復 x86-64 Linux 遊戲（例如 *Astral Ascent* `1280930`）無法載入 `steamclient.so` 的問題。
3. **同時生成 `en_US.UTF-8` 與 `zh_TW.UTF-8` locale**：避免 `SteamLinuxRuntime_4-arm64` 每次啟動額外花 3–5 秒執行 `pv-locale-gen`。

## 遊戲測試清單（24 / 24）

| 遊戲名稱 | AppID | 執行層 / 相容工具 | 狀態 | 單一遊戲調整 | 開窗時間 / RSS 與備註 |
|---|---|---|---|---|---|
| Astral Ascent | `1280930` | Linux x86-64（`SteamLinuxRuntime_sniper` + FEX） | ✅ 啟動驗證通過 | 無（全域 symlink） | `26.4s` / `1473.2 MB`；已驗證 `Loading...` 載入畫面。依賴全域 `~/.steam/sdk64` symlink。 |
| Balatro | `2379780` | `Proton Experimental (ARM64)` | ✅ 啟動驗證通過 | 無 | `22.6s` / `564.9 MB`；首次啟動會執行 `iscriptevaluator.exe`。 |
| BALL x PIT | `2062430` | `Proton Experimental (ARM64)` | ✅ 啟動驗證通過 | 無 | `26.5s` / `1274.4 MB`。 |
| BlazBlue Centralfiction | `586140` | `Proton Experimental (ARM64)` | ✅ 啟動驗證通過 | 無 | `20.5s` / `612.1 MB`。 |
| Brotato | `1942280` | Linux x86-64（`SteamLinuxRuntime_sniper` + FEX） | ✅ 啟動驗證通過 | 無（全域環境變數） | `12.3s` / `590.1 MB`；依賴全域 `STEAM_COMPAT_GRAPHICS_PROVIDER`。 |
| Dispatch | `2592160` | `Proton Experimental (ARM64)` | ✅ 啟動驗證通過 | 無 | `76.0s` / `1030.2 MB`；首次啟動會執行 `iscriptevaluator.exe`。 |
| Dome Keeper | `1637320` | Linux x86-64（FEX） | ✅ 啟動驗證通過 | 無（全域環境變數） | `18.5s` / `761.0 MB`；依賴全域 `STEAM_COMPAT_GRAPHICS_PROVIDER`。 |
| GUILTY GEAR -STRIVE- | `1384160` | `Proton Experimental (ARM64)` | ✅ 啟動驗證通過 | 無 | `84.4s` / `1247.8 MB`；首次啟動會執行 `iscriptevaluator.exe`；開窗 `8 秒` 截圖為純黑載入畫面，無錯誤視窗。 |
| Guns, Gore & Cannoli | `322210` | `Proton Experimental (ARM64)` | ✅ 啟動驗證通過 | 無 | `24.6s` / `453.9 MB`。 |
| Guns, Gore and Cannoli 2 | `525510` | `Proton Experimental (ARM64)` | ✅ 啟動驗證通過 | 無 | `20.4s` / `517.8 MB`。 |
| Hades | `1145360` | `Proton Experimental (ARM64)` | ✅ 啟動驗證通過 | 無 | `16.2s` / `557.9 MB`；啟動選單請選 `DirectX - Default`；已驗證紅色月桂葉載入條。 |
| Hades II | `1145350` | `Proton Experimental (ARM64)` | 🔧 需手動調整 | `VKD3D_FEATURE_LEVEL=12_1 %command%` | `89.0s` / `957.1 MB`；已驗證 Supergiant Games Logo 與進度條。詳見下方說明。 |
| Hollow Knight | `367520` | `Proton 11.0 (ARM64)` | ✅ 啟動驗證通過 | 無 | `40.7s` / `705.1 MB`；開窗 `8 秒` 截圖為純黑載入畫面，無錯誤視窗。 |
| Hollow Knight: Silksong | `1030300` | Linux x86-64（FEX） | ✅ 啟動驗證通過 | 無（全域環境變數） | `24.7s` / `832.0 MB`；依賴全域 `STEAM_COMPAT_GRAPHICS_PROVIDER`；開窗 `8 秒` 截圖為純黑載入畫面，無錯誤視窗。 |
| Into the Breach | `590380` | Linux x86-64（`SteamLinuxRuntime_sniper` + FEX） | 🔧 需手動調整 | 強制相容工具 → `Steam Linux Runtime 3.0 (sniper)` | `10.1s` / `328.9 MB`；已驗證像素風 `LOADING` 進度條。詳見下方說明。 |
| Nine Parchments | `471550` | `Proton Experimental (ARM64)` | ✅ 啟動驗證通過 | 無 | `66.7s` / `970.5 MB`；首次啟動會執行 `iscriptevaluator.exe`；已驗證啟動美術圖。 |
| Palworld | `1623730` | `Proton Experimental (ARM64)` | ✅ 啟動驗證通過 | 無 | `100.2s` / `1175.5 MB`；啟動選單請選預設（非 DX12）；開窗 `8 秒` 截圖為純黑 UE5 初始載入畫面，無錯誤視窗。 |
| SHINOBI: Art of Vengeance | `2361770` | `Proton Experimental (ARM64)` | ✅ 啟動驗證通過 | 無 | `44.9s` / `1103.0 MB`；已驗證右下角忍者載入圖示。 |
| Sid Meier's Civilization VI | `289070` | Linux x86-64（FEX + `soldier`/`scout`） | ✅ 啟動驗證通過 | 無 | `22.3s` / `768.6 MB`；已驗證 `LOADING, Please Wait...`。 |
| Stardew Valley | `413150` | Linux x86-64（FEX） | ✅ 啟動驗證通過 | 無（全域環境變數） | `36.9s` / `1077.3 MB`；依賴全域 `STEAM_COMPAT_GRAPHICS_PROVIDER`。 |
| Streets of Rage 4 | `985890` | Linux x86-64（FEX） | ✅ 啟動驗證通過 | 無（全域環境變數） | `16.4s` / `701.0 MB`；依賴全域 `STEAM_COMPAT_GRAPHICS_PROVIDER`；開窗 `8 秒` 截圖為純黑載入畫面，無錯誤視窗。 |
| Tetris Effect: Connected | `1003590` | `Proton Experimental (ARM64)` | ✅ 啟動驗證通過 | 無 | `97.1s` / `1007.7 MB`；啟動選單請選預設（非 VR）；開窗 `8 秒` 為黑底視窗載入中，無錯誤視窗。 |
| Yield! Fall of Rome | `1561960` | `Proton Experimental (ARM64)` | ✅ 啟動驗證通過 | 無 | `8.2s` / `662.8 MB`；已驗證白底淡入初始畫面。 |
| 群侠传：幸存者 | `4957110` | `Proton Experimental (ARM64)` | ✅ 可遊玩 | 無 | `10.2s` / `838.1 MB`；先前已實機驗證 Freedreno FD740 OpenGL 4.6 穩定 60 FPS、PipeWire 48 kHz 音訊與雲端存檔。 |

## 單一遊戲修復說明與遊玩提醒

### Into the Breach（`590380`）
- **症狀**：啟動後立即結束（`exit code 0`），沒有出現視窗。
- **根因**：Steam 將 x86-64 Linux 的 `Breach` 執行檔誤映射為 `native`，未透過 `FEX-Emu` 包裝執行。
- **修復方式**：在 Steam 遊戲 **內容 → 相容性** 勾選「強制使用特定 Steam Play 相容性工具」，並選擇 **`Steam Linux Runtime 3.0 (sniper)`**（`config.vdf` 對應名稱為 `SteamLinuxRuntime_sniper`）。

### Hades II（`1145350`）
- **症狀**：跳出小型亂碼 `#32770` Wine 錯誤對話框，記憶體停在約 `278 MB`。
- **根因**：`Hades2.exe` 僅使用 D3D12 渲染器；`vkd3d-proton` 在 Turnip Adreno 740（Mesa `26.3.3`）上拒絕功能層級 `0xc100` / `0xc000`，回報 `No available D3D12 adapter found`。
- **修復方式**：在 Steam 遊戲 **內容 → 一般 → 啟動選項** 填入：
  ```text
  VKD3D_FEATURE_LEVEL=12_1 %command%
  ```
  套用後即可正常進入 **Supergiant Games** Logo 與載入進度條（`957.1 MB` RSS）。

### 一般注意事項
- **耐心等待首次啟動與 shader 預編譯**：較大的 Proton／Unreal／D3D12 遊戲（如 `471550`、`1003590`、`1145350`、`1384160`、`1623730`、`2592160`）常需 **60–110 秒** 執行 `iscriptevaluator.exe` 與著色器暖機後才會開窗，請勿提早關閉。
- **多重啟動選項提示**：包含 VR 或多渲染器選項的遊戲（*Hades*、*Palworld*、*Tetris Effect: Connected*）會先跳出啟動方式選單，請選預設（非 VR／非 DX12）選項。
- **排查其他無法啟動的遊戲**：可直接使用獨立維護的 Decky 除錯外掛 **RP6 Agent Doctor**（[tern/decky-agent-doctor](https://github.com/tern/decky-agent-doctor)），自動收集 Steam／Proton／引擎日誌並交由本機 AI Agent（建議 `codex`）診斷根因。
- **穩定性備註**：本輪測試前曾發生一次核心 `drm/msm` AB-BA GPU 死鎖（`gpu-worker` 持有 `gpu->lock` 卡在 `a6xx_gmu_set_oob`，`irq/23-arm-smmu` 清空 `fault_coredump_done` 後等待 `gpu->lock`）；24 款測試期間未再發生 GPU 死鎖或 OOM，且已於 `7.3.0-omarchy-rp6+ #6` 透過 [0008-drm-msm-avoid-fault-coredump-deadlock-during-recovery.patch](../patches/kernel/0008-drm-msm-avoid-fault-coredump-deadlock-during-recovery.patch) 與 [0009-drm-msm-free-crash-state-asynchronously.patch](../patches/kernel/0009-drm-msm-free-crash-state-asynchronously.patch) 從核心端根治並完成實機開機驗證。
