# RP6 Power Control

[English](README.md) | **繁體中文**

專為 [Retroid Pocket 6（omarchy-rp6）](../../README.zh-TW.md) 設計的 **Decky Loader** 外掛，讓你在 Steam 快速存取選單（QAM）內直接切換 SM8550 四檔效能、獨立覆寫風扇模式、設定每款遊戲獨立檔位，並查看即時硬體狀態。

## 實機截圖

| Decky QAM 入口 | RP6 Power Control 面板 |
|---|---|
| <img src="../../docs/images/rp6-decky-power-qam.png" width="440" alt="Steam Big Picture Decky QAM 分頁中的 RP6 Power Control"> | <img src="../../docs/images/rp6-decky-power-panel.png" width="440" alt="RP6 Power Control 外掛面板：四檔效能滑桿、風扇覆寫與即時硬體狀態"> |

## 四檔 SM8550 效能對照

| 檔位 | ID | CPU 上限（`policy0` / `policy3` / `policy7`） | GPU（`3d00000.gpu`） | 預設風扇 | 適用場景 |
|---|---|---|---|---|---|
| **省電** | `eco` | `1459 / 1785 / 1843 MHz` | `220–475 MHz`（`simple_ondemand`） | `quiet` | 2D 遊戲、模擬器、最長續航 |
| **平衡** | `balanced` | `1555 / 2054 / 2092 MHz` | `220–615 MHz`（`simple_ondemand`） | `balanced` | 日常獨立與輕度 3D、溫控平衡 |
| **效能** | `performance` | `1785 / 2323 / 2476 MHz` | `220–680 MHz`（`simple_ondemand`） | `balanced` | 高負載 3D／Proton、避開 X3 滿頻撞熱牆 |
| **極限** | `max` | `2016 / 2803 / 3187 MHz` | `220–680 MHz`（`performance`） | `performance` | 全速釋放（CPU／GPU 滿頻） |

## 功能特色

- **四段效能滑桿**：一次同步調整 CPU `cpufreq` 叢集上限（`policy0`、`policy3`、`policy7`）、GPU `devfreq`（`3d00000.gpu`）與連動風扇模式。
- **獨立風扇覆寫**：支援 `跟隨檔位 (follow)`、`靜音 (quiet)`、`平衡 (balanced)`、`效能 (performance)` 與 `系統自動 (auto)`。
- **全域與每遊戲獨立設定**：遊戲執行中開啟「**使用此遊戲獨立設定**」，背景監聽 `Router.MainRunningApp`，進出遊戲時自動切換並於離開後還原全域檔位。
- **即時硬體狀態（每 2 秒更新）**：即時顯示 CPU 三叢集時脈／上限與 `cpuss0`／`cpu7` 溫度、GPU 時脈／調度／溫度、風扇 RPM／PWM／模式，以及電池電量／狀態／實際瓦數（`current_now * voltage_now`）／溫度。
- **搖桿燈環 (RGB) 控制**：共用 `/usr/local/bin/rp6-rgb`（`leds_htr3212`，硬體亮度上限 `180/255`），支援開關、7 種預設燈色、亮度調整與開機還原，並透過 `rp6-rgb-sleep` 在 `s2idle` 休眠前自動熄燈、喚醒後還原。
- **單一真相來源**：直接共用 `/usr/local/bin/rp6-power-mode` 與 `/usr/local/bin/rp6-rgb`，設定分別持久化於 `/var/lib/rp6/power-mode.json` 與 `/var/lib/rp6/rgb.json`，並由 `rp6-power-restore.service` 與 `rp6-gamescope-session` 在開機及切換遊戲模式時自動還原。

## 安裝與指令列用法

於專案根目錄部署至 RP6：

```bash
./scripts/27-phase5-decky-power-control.sh --host rp6
# 若 dist/index.js 已建置完成，可略過本地 npm build：
./scripts/27-phase5-decky-power-control.sh --host rp6 --skip-build
```

也可透過 SSH 或終端機直接操作同一套控制器：

```bash
rp6-power-mode status
rp6-power-mode status --json
rp6-power-mode set performance
rp6-power-mode set max --fan quiet
rp6-power-mode fan follow
rp6-power-mode restore

rp6-rgb status
rp6-rgb set cyan --brightness 40
rp6-rgb off
```
