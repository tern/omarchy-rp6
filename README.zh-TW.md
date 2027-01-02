# omarchy-rp6

[English](README.md) | **繁體中文** | [简体中文](README.zh-CN.md)

為 **Retroid Pocket 6（RP6，Qualcomm QCS8550 / SM8550，Adreno 740）** 打造的原生（native）**Omarchy 4.6.3（Arch Linux ARM64 + Hyprland 0.57.2 + Quickshell）** 移植專案。

全程採**無損原廠 UEFI（`VOL−`）+ microSD 雙系統**路線，不使用 proot / chroot，也**不會寫入內部 UFS、`abl_a` 或 `abl_b` 分割區**。

完整技術規劃書：[docs/omarchy-rp6-porting-plan.zh-TW.md](docs/omarchy-rp6-porting-plan.zh-TW.md)

實機驗收與交接紀錄：[docs/AGY-HANDOFF.zh-TW.md](docs/AGY-HANDOFF.zh-TW.md)

<p align="center">
  <img src="docs/images/rp6-omarchy.png" width="920" alt="Retroid Pocket 6 執行 Omarchy 桌面">
</p>

機身是灰色 RP6 正面照（十字鍵在上、右側彩色按鍵）。螢幕是這台機器在 2026-12-24 22:23 的 `grim` 截圖。

## 目錄

- [實機驗證狀態](#實機驗證狀態2026-12-26phase-14a-已通過phase-4b-推進中)
- [掌機大圖示啟動器與遊戲模式](#掌機大圖示啟動器與遊戲模式)
  - [Steam／Proton 遊玩注意事項](#steamproton-遊玩注意事項)
  - [Decky Loader 與 RP6 Agent Doctor（AI 遊戲除錯外掛）](#decky-loader-與-rp6-agent-doctorai-遊戲除錯外掛)
  - [RP6 Power Control（四檔效能 Decky 外掛）](#rp6-power-control四檔效能-decky-外掛)
- [螢幕鍵盤（Squeekboard + Fcitx5）](#螢幕鍵盤squeekboard--fcitx5)
- [中文語音聽寫與朗讀](#中文語音聽寫與朗讀)
- [架構與核心補丁](#架構與核心補丁)
- [目錄結構](#目錄結構)
- [前置需求（x86_64 Arch / Omarchy 開發機）](#前置需求x86_64-arch--omarchy-開發機)
- [完整建置與部署流程](#完整建置與部署流程)
  - [Phase 1：建立與燒錄可開機 microSD 映像](#phase-1建立與燒錄可開機-microsd-映像)
  - [Phase 2–5：在實機部署完整 Omarchy 4.6.3 桌面、擴容與遊戲模式](#phase-25在實機部署完整-omarchy-463-桌面擴容與遊戲模式)
- [重要安全提醒與致謝](#重要安全提醒與致謝)
- [授權](#授權)

## 實機驗證狀態（2026-12-26，Phase 1–4A 已通過、Phase 4B 推進中）

| 子系統 | 狀態 | 備註 |
|---|---|---|
| 核心與開機 | ✅ 正常 | `7.3.0-omarchy-rp6+`，原廠 UEFI（`VOL−`）+ standalone GRUB AA64 + `OMARCHY_ESP` / `OMARCHY_ROOT` |
| 內建螢幕 | ✅ 正常 | Visionox VTDR6130 `1080×1920@120Hz` DSC AMOLED，`fbcon=rotate:3` / Wayland `transform=1`（正立橫向、`scale=1.5`），冷／熱重開機直接點亮 |
| GPU 加速 | ✅ 正常 | Freedreno FD740 OpenGL 4.6 / GLES 3.2、Turnip Adreno 740 Vulkan 1.4.363（Mesa 26.3.2） |
| 觸控 | ✅ 正常 | FocalTech FT5452（`generic ft5x06 (8d)`），`input.touchdevice.transform = 1`，四象限點擊精準對齊 |
| 手把 | ✅ 正常 | `RetroidPocket Gamepad`（`rsinput`, `0x2020:0x3001`, `event1` / `js0`）類比搖桿與扳機即時讀取正常 |
| 音訊 | ✅ 正常 | AudioReach + `SM8550-RetroidPocket-I2S` + `snd-soc-aw88166` 雙喇叭立體聲（440Hz 實聽通過）+ PipeWire / WirePlumber / RTKit |
| 藍牙 5.4 | ✅ 正常 | WCN7850 `hci0` 透過 `rp6-bt-bdaddr.service` 設定固定本地管理位址（`02:52:50:XX:YY:ZZ`），`bt-agent` 自動就緒 |
| Wi-Fi 7 | ✅ 正常 | WCN7850 `wlp1s0`（`ath12k_wifi7`）已驗證 5GHz AP 連線與套件下載 |
| USB-C 除錯網路 | ✅ 正常 | `rp6-usb-gadget.service`（USB ECM `172.16.42.1/24`）免密碼 SSH |
| 電源／溫控／背光 | ✅ 正常 | `upower`（`qcom-battmgr-bat`）、`omarchy-power-profiles-daemon`、`pwmfan`、`brightnessctl`（螢幕與 RGB 搖桿燈） |
| 完整桌面 | ✅ 正常 | `omarchy 4.6.3-1` + `greetd`（`graphical.target` 自動登入 `tty1`）+ `Quickshell`（頂部狀態列、App Grid dock、`.webp` 桌布），system/user failed units 皆為 `0`，無 polkit 彈窗 |
| microSD 擴容 | ✅ 正常 | `19-phase4-expand-rootfs.sh` 已驗證線上擴展 `OMARCHY_ROOT`（ext4）至 1 TB microSD 完整容量（`953.1 GiB` / `895 GiB` 可用） |
| 掌機 UX / 休眠 | ✅ Phase 4B | 已驗證 `s2idle`、桌面搖桿／面鍵／右搖桿切換、主題化 Squeekboard + Fcitx5 螢幕鍵盤（英文／注音／行列30，雙手分欄與置中）、中文語音讀寫（`voxtype-bin 1.4.0` + `SenseVoiceSmall-Q8_0.gguf` + `opencc s2twp`、雙軌 `rp6-tts`、PipeWire `rnnoise`）、`rp6.launcher` 大圖示掌機啟動器（`SUPER+SHIFT+L`、頂部列＋Dock）、`rp6-gaming-mode`（`steam`/`retroarch`/`ppsspp`）、`rp6-ui-scale`（`1.5×`/`2.0×`）、`rp6-screen-off`、`rp6-backlight.service`、`rp6-mirror`（`wayvnc`）、`rp6-fand` / `rp6-fan-mode` 風扇曲線、`zram-generator`（`5.6G` `lzo-rle`）與 `journald` 上限（`64M` / `14day`）。Desktop 模式 `M1` 送 `Super+Ctrl+T`、`M2` 送 `Super+W`（關閉視窗）、`X` 送 `Backspace`、`Start` 為 Push-to-Talk 語音聽寫（`KeyF14` → `XF86Launch5`）；Gamepad 模式維持原遊戲手把定義 |
| 外接擴充 / 遊戲 | 🚧 Phase 4 | 已安裝 `steam`、`fex-emu`、`fex-emu-steam`、`retroarch`、`ppsspp`。已透過 `rp6-fex-mesa.service` 在 `fex-emu-rootfs-arch` 上疊加 x86_64/i686 Turnip + Freedreno，`FEXBash vulkaninfo` 已可識別 `Turnip Adreno (TM) 740`（Mesa `26.3.1`）。內建麥克風收音已實測通過（`peak=19143/32767`）。Steam + `Proton Experimental (ARM64)` / `FEX-Emu` 已完成 [**24 / 24** 款已安裝遊戲啟動驗證](docs/tested-games.zh-TW.md)（套用 `STEAM_COMPAT_GRAPHICS_PROVIDER` 與 `~/.steam/sdk{64,32}` 後有 22 款可直接啟動，另含 *Into the Breach* 與 *Hades II* 單一遊戲修復；《群侠传：幸存者》AppID `4957110` 已實機驗證 Freedreno FD740 OpenGL 4.6 穩定 60 FPS、PipeWire 48 kHz 音訊與雲端存檔）。核心 `7.3.0-omarchy-rp6+ #6` 已整合 `drm/msm` GPU 復原死鎖補丁 `0008`–`0009`。已安裝 Decky Loader `v4.0.0` ARM64（`plugin_loader.service`）與獨立維護的 [RP6 Agent Doctor](https://github.com/tern/decky-agent-doctor) QAM 除錯外掛（`25-phase4-decky-agent-doctor.sh`），並完成實機故障注入與修復驗證（`codex` 診斷出 `WINEDLLOVERRIDES=opengl32=d` 並恢復正常啟動）。DP Alt Mode、DP0 音訊與 3.5mm 耳機尚未驗證 |

## 掌機大圖示啟動器與遊戲模式

- **`rp6.launcher`（Omarchy 原生外掛）**：按下 `Select`（Desktop 模式）或 `SUPER + SHIFT + L`、點擊頂部列手把圖示或底部 Dock 四色格狀圖示，即可開啟跟隨主題配色的超大圖示啟動器（**常用 Apps**、**遊戲模式**、**掌機快控** 三個分頁）。支援直接觸控或純手把操作（方向鍵／左搖桿移動、`A`/`Enter` 執行、`L1`/`R1` 切分頁、`B`/`Esc` 關閉）。
- **獨立 Gamescope 遊戲模式（Phase 5，`26-phase5-gamescope-session.sh`）**：保留 Omarchy 原生 `greetd` + `uwsm` + Plymouth，透過 `rp6-session-launcher` 切換 **Omarchy 桌面 ↔ 獨立 DRM `gamescope` + `mangoapp` + Steam Gamepad UI 會話**（預設開機進桌面，可用 `rp6-session-select set-default gamescope` 變更；連敗 2 次短時間退出自動退回桌面）。從 `rp6.launcher`「**獨立遊戲模式**」或執行 `rp6-session-select gamescope` 即可切換（透過 `rp6-input-mode gamescope` 將 InputPlumber 切至原生 **`deck-uhid`**（`28de:12f0`）Steam Deck 目標並載入 `rp6-gamescope.yaml`、切換 `balanced` 風扇與固定 `linux_arm64_stable` 通道避免 `-steamos3` 切回過時 `steamdeck_stable`）；在 Steam 電源選單點「切換到桌面」（呼叫 `steamos-session-select`）或執行 `rp6-session-select desktop` 即可無縫返回桌面（還原為 `xbox-elite`）。`rp6-gamescope.yaml` 會把 RP6 實體彩色任天堂面鍵（右 A 紅、下 B 黃、上 X 藍、左 Y 綠）對齊至 `deck-uhid` 的 `a`/`b`/`x`/`y`，使 Steam 關閉「使用任天堂按鍵配置」時下方提示顯示 `A 選擇 B 返回`，並保留原生 Quick Access（`...`）、`Select`（檢視鍵）、`L4`/`R4` 與 `RightStick`（R3）。同時部署 `rp6-wifi-unpin-mac`（NM systemd drop-in + dispatcher + `22-rp6-wifi-mac.conf`），防止 Steam 的 `UpgradeInterfaceNameBoundActiveConnection` 將 Wi-Fi 設定檔鎖死在 WCN7850 每次開機變動的隨機 MAC 並關閉 `ath12k` 掃描 MAC 隨機化。效能內嵌介面改以 `mangohud-rp6`（`pkgbuilds/mangohud-rp6/` + `patches/mangohud/` 共 10 份補丁）取代原版 `mangohud`，使 `mangoapp` 正確顯示 Adreno `msm_dpu` GPU 負載／溫度／devfreq 時脈（`3d00000.gpu`）、`drm-resident-memory` VRAM 與 `qcom-battmgr-bat` 電量／瓦數（`current_now * voltage_now`）／剩餘時間（`time_to_empty_avg`），隱藏 SM8550 未暴露的獨立 CPU／GPU 瓦數欄位，並將 HUD 重繪節流至 20 Hz 以避免重複渲染與 X11 輪詢。自訂參數（如 `ORIENTATION`、`REFRESH_RATE`、`FAN_MODE`）可寫入 `~/.config/rp6/gamescope-session.conf`。
- **RP6 Power Control（`27-phase5-decky-power-control.sh`）**：Decky Loader 外掛（`decky/rp6-power-control/`），共用底層 `rp6-power-mode` CLI 與開機還原服務 `rp6-power-restore.service`。提供四檔 SM8550 效能（`eco`／`balanced`／`performance`／`max`，同步控制 CPU `policy0/3/7`、GPU `3d00000.gpu` 與連動風扇）、獨立風扇覆寫（`follow`／`quiet`／`balanced`／`performance`／`auto`）、每遊戲獨立檔位自動切換、即時 CPU／GPU／風扇／電池狀態，設定持久化於 `/var/lib/rp6/power-mode.json`。
- **`rp6-gaming-mode`**：留在桌面內一鍵開啟 **Steam Big Picture**、**RetroArch** 或 **PPSSPP**，自動隱藏螢幕鍵盤、切為 `RP6 Nintendo Gamepad` 手把模式並開啟 `balanced` 風扇曲線；結束後（或執行 `rp6-gaming-mode desktop`）自動還原原本的輸入與風扇模式。
- **`rp6-ui-scale`**：免重登即時切換 `DSI-1` 縮放倍率 `1.5×`（`1280×720`）↔ `2.0×`（`960×540`）。
- **關螢幕與自動切換風扇（`rp6-screen-off`）**：短按**電源鍵**（`XF86PowerOff`）、按 **`SUPER + ALT + O`** 或點擊 Dock 圖示即可關閉螢幕並維持系統清醒，同時自動切換為 `quiet` 靜音風扇（`--fan-mode quiet`），喚醒時自動恢復 `balanced`（`--wake-fan-mode balanced`，含 `1.5 秒` 防誤觸冷卻）。
- **閒置自動關螢幕（`shell.json`）**：`rp6.launcher` 會監聽 `~/.config/omarchy/shell.json` 中的 `idle.screenOff`（秒數，例如 `600` = 10 分鐘），閒置時自動呼叫 `rp6-screen-off` 而不進入休眠；Steam 遊戲視窗（`^steam_app_.*`）處於焦點時透過 `idle_inhibit = "focus"` 自動抑制閒置。
- **Omarchy 系統介面語言**：`04-build-sd-image.sh` 會將 `/etc/locale.conf` 設為 `zh_TW.UTF-8`，`18-phase3-omarchy-polish.sh` 在尚未設定時會自動以 `omarchy-language seed zh-TW` 預填繁體中文介面。既有系統或想隨時切換語言，執行 `omarchy language zh-TW`（或 `omarchy language en`／`omarchy language list`）即可。

### Steam／Proton 遊玩注意事項

- **已測試遊戲名單（`24 / 24` 驗證通過）**：完整 Proton ARM64 與 FEX Linux 遊戲相容性列表見 [docs/tested-games.zh-TW.md](docs/tested-games.zh-TW.md)（套用全域 `STEAM_COMPAT_GRAPHICS_PROVIDER` 與 `~/.steam/sdk{64,32}` 後有 22 款可直接啟動；*Into the Breach* 需強制指定 `Steam Linux Runtime 3.0 (sniper)`，*Hades II* 需加 `VKD3D_FEATURE_LEVEL=12_1 %command%`）。
- **建議從 Big Picture 啟動（`rp6-gaming-mode steam`）**：`configs/omarchy-hypr/looknfeel.lua` 會將 `^steam_app_.*` 視窗設為浮動置中以避免固定比例引擎閃爍，並對 `^Steam Big Picture (Mode|模式)$` 設定 `tile = true`、`fullscreen = true` 與 `hl.on("window.active", ...)` 自動拉回全螢幕，避免退出遊戲後 Big Picture 掉成超大浮動視窗卡出畫面外（需要時按**右搖桿下壓**／`Super+Shift+G` 可隨時切換手把／桌面模式）。若從桌面模式直接開啟，頂部狀態列會遮住最上方約 43 px，需手動切全螢幕。
- **手把與 Steam Input**：`rp6-gaming-mode` 會將 InputPlumber 切為 `RP6 Nintendo Gamepad`（Xbox 手把）。採 Steam Input 直通設定的遊戲在剛進入時可能先顯示鍵盤提示，按任一手把鍵通常會自動切換；若遊戲不吃直通輸入，可在 Steam 遊戲屬性改開「啟用 Steam 輸入」。
- **首次啟動與大更新後 shader 暖機**：`04-build-sd-image.sh` 與 `21-phase4-steam-fex.sh` 已會同時生成 `en_US.UTF-8` 與 `zh_TW.UTF-8`，避免 `SteamLinuxRuntime_4-arm64` 每次啟動額外花 3–5 秒跑 `pv-locale-gen`（容器啟動縮短至約 0.7 秒）。但遊戲首次啟動或大更新後，仍會有 Proton prefix 建立與引擎 shader 預編譯（例如 Godot 的《群侠传：幸存者》會先顯示約 10–15 秒純灰畫面，再花 20–35 秒編譯 138 個 shader；完成後重開約 7 秒即可穩定 60 FPS 進畫面），看到灰畫面請稍候勿提早關閉。
- **保留本機 `looknfeel.lua` 覆寫提醒**：重跑 `scripts/21-phase4-steam-fex.sh` 會以 `configs/omarchy-hypr/looknfeel.lua` 整檔覆蓋 `~/.config/hypr/looknfeel.lua`。若實機有額外設定（例如 `cursor = { no_hardware_cursors = true }`），重跑前請先備份或收進 repo。

### Decky Loader 與 RP6 Agent Doctor（AI 遊戲除錯外掛）

- **安裝與部署**：外掛原始碼獨立維護於 [tern/decky-agent-doctor](https://github.com/tern/decky-agent-doctor)。執行 `./scripts/25-phase4-decky-agent-doctor.sh --host rp6` 會安裝原生 ARM64 版 Decky Loader `v4.0.0`、啟用 Steam CEF 遠端除錯與 `plugin_loader.service`，並優先使用相鄰的 `../decky-agent-doctor`（否則自動 clone 至 `build/decky-agent-doctor`）後建置部署（可用 `--plugin-dir <path>` 指定目錄，或加 `--skip-build` 略過前端建置）。
- **遊戲內 QAM 使用流程**：在 Steam Big Picture 按下 Guide 鍵開啟快速存取選單（QAM）→ 切換至 Decky 分頁 → 開啟 **RP6 Agent Doctor** → 選擇遊戲與本機 AI Agent（`auto` 預設優先使用 `codex`，亦會偵測 `grok` 與 `agy`），可視需要開啟 `PROTON_LOG`，輸入症狀後開始診斷。後端會收集 Steam／Proton／引擎日誌、locale／Vulkan／journal／coredump 資訊及映射中的 Hyprland 視窗標題（可抓到 Wine 錯誤彈窗），並提供一鍵修復動作（例如透過 `SteamClient.Apps.SetAppLaunchOptions` 更新啟動選項並自動備份還原，或清除 Shader 快取）。
- **實測備註**：已在《群侠传：幸存者》（`4957110`）注入 `WINEDLLOVERRIDES=opengl32=d`（重現 `Unable to initialize video driver` 卡死）進行端到端測試 — `codex` 約 18 秒即精準指出根因，套用建議的啟動選項修復後以 Freedreno FD740 OpenGL 4.6 正常開機。註：`grok` 在完整診斷資料量下可能觸及 120 秒逾時；`agy` 需先於互動式終端完成登入。

| Decky QAM 入口 | RP6 Agent Doctor 面板（繁體中文介面） |
|---|---|
| <img src="docs/images/rp6-decky-qam.png" width="440" alt="Steam Big Picture Decky QAM 分頁中的 RP6 Agent Doctor"> | <img src="docs/images/rp6-decky-doctor-panel.png" width="440" alt="Steam Big Picture 內的 RP6 Agent Doctor 外掛面板"> |

### RP6 Power Control（四檔效能 Decky 外掛）

- **安裝與部署**：外掛原始碼整合於 [decky/rp6-power-control/](decky/rp6-power-control/README.zh-TW.md)（完整 SM8550 頻率對照與 CLI 用法詳見外掛說明）。執行 `./scripts/27-phase5-decky-power-control.sh --host rp6` 即可編譯並部署外掛、共用 `rp6-power-mode` CLI 與 `rp6-power-restore.service`。
- **遊戲內 QAM 操作**：開啟快速存取選單 → Decky 分頁 → **RP6 Power Control**，可透過四段滑桿切換 **省電**（`1459/1785/1843` + GPU `475 MHz`）／**平衡**（`1555/2054/2092` + GPU `615 MHz`）／**效能**（`1785/2323/2476` + GPU `680 MHz`）／**極限**（`2016/2803/3187` + GPU `680 MHz performance`），獨立覆寫風扇模式（`follow`／`quiet`／`balanced`／`performance`／`auto`）、切換**每款遊戲獨立設定**，並即時檢視 CPU／GPU／風扇／電池狀態（每 2 秒更新）。

| Decky QAM 入口 | RP6 Power Control 面板（繁體中文介面） |
|---|---|
| <img src="docs/images/rp6-decky-power-qam.png" width="440" alt="Steam Big Picture Decky QAM 分頁中的 RP6 Power Control"> | <img src="docs/images/rp6-decky-power-panel.png" width="440" alt="RP6 Power Control 外掛面板：四檔效能滑桿、風扇覆寫與即時硬體狀態"> |

<p align="center">
  <img src="docs/images/rp6-launcher.png" width="760" alt="RP6 大圖示掌機啟動器">
</p>

| `1.5×` 縮放（`1280×720` — 資訊量較多） | `2.0×` 縮放（`960×540` — 掌機文字較大） |
|---|---|
| <img src="docs/images/rp6-agent-scale-15x.png" width="440" alt="RP6 1.5x 縮放下開啟 Agent 視窗實機截圖"> | <img src="docs/images/rp6-agent-scale-2x.png" width="440" alt="RP6 2.0x 縮放下開啟 Agent 視窗實機截圖"> |

## 螢幕鍵盤（Squeekboard + Fcitx5）

- **三種輸入法循環與觸控選字列**：點擊動作列 `IME` 鍵或底部地球鍵（`rp6-ime-toggle` + `fcitx5`），可在 **英文（US）** → **大千注音（`fcitx5-rime` `bopomofo_tw`，即時自動選字與一鍵上字）** → **行列30（`fcitx5-array`）** 之間循環，並同時提供一般與 `terminal/` 版型。`rp6-ime-candidates`（`gtk-layer-shell` Kimpanel）會在鍵盤正上方停靠大按鈕觸控選字列與 `◀`/`▶` 翻頁鍵，點擊不會搶走焦點。
- **雙手分欄（預設）與置中切換**：雙手模式將左右鍵區貼齊螢幕兩側（`1280×270` 內以 `470 + 320 空白間距 + 470` 排列），方便雙手握持掌機時以拇指輸入；點擊動作列 **`置中` / `雙手`**（`rp6-osk-layout`）即可在三種輸入法下免重啟即時切換。
- **自動跟隨 Omarchy 主題**：`rp6-keyboard-theme`（含 `theme-set.d` hook）會依目前 `colors.toml` 與等寬字型自動產生樣式。動作列改用限定於 `hl-virtual-keyboard-squeekboard` 的 `F8`–`F12`（皆位於 `keymap_idx = 0`），避免 Hyprland + `fcitx5` 快取錯誤的 XKB keymap。

| 輸入法 | 雙手分欄（預設） | 置中模式 |
|---|---|---|
| **英文（US）** | <img src="docs/images/rp6-osk-split-en.png" width="440" alt="英文雙手分欄螢幕鍵盤"> | <img src="docs/images/rp6-osk-center-en.png" width="440" alt="英文置中螢幕鍵盤"> |
| **大千注音** | <img src="docs/images/rp6-osk-split-zhuyin.png" width="440" alt="注音雙手分欄螢幕鍵盤"> | <img src="docs/images/rp6-osk-center-zhuyin.png" width="440" alt="注音置中螢幕鍵盤"> |
| **行列30** | <img src="docs/images/rp6-osk-split-array.png" width="440" alt="行列30雙手分欄螢幕鍵盤"> | <img src="docs/images/rp6-osk-center-array.png" width="440" alt="行列30置中螢幕鍵盤"> |

| 注音觸控選字列（Rime `bopomofo_tw`） | 行列30 觸控選字列（`fcitx5-array`） |
|---|---|
| <img src="docs/images/rp6-osk-candidates-zhuyin.png" width="440" alt="注音觸控選字列顯示你好與相關候選詞"> | <img src="docs/images/rp6-osk-candidates-array.png" width="440" alt="行列30觸控選字列顯示溫與渭"> |

## 中文語音聽寫與朗讀

完整調研報告：[docs/rp6-zh-voice-io-report.html](docs/rp6-zh-voice-io-report.html)

- **語音聽寫／STT（`rp6-voice-input` + `voxtype-bin 1.4.0`）**：在桌面模式按住右上方 **`Start`** 鍵（InputPlumber 送出 `KeyF14` → XKB `XF86Launch5`），或按 `SUPER + SHIFT + V` 切換。採用純 CPU `SenseVoiceSmall-Q8_0.gguf`（`neon-i8mm`，不開 Vulkan；顯式設定 `architecture = "sensevoice"`），開始錄音時自動停止播放中的 TTS 並收合 Squeekboard；辨識後經 `rp6-voice-postprocess` 剝除 `<|...|>` 標籤並執行單次 `opencc -c s2twp.json`，最後走剪貼簿通用貼上並自動還原。Gamepad 模式保留原遊戲 `Start` 鍵。
- **語音朗讀／TTS（`rp6-tts`）**：反白選取或複製文字後按 `SUPER + SHIFT + R`（或由 App Grid 執行「朗讀選取文字」），再按一次即可立即停止。線上優先使用 `edge-tts >= 7.4.3` 台灣腔（`zh-TW-HsiaoChenNeural`、備援 `zh-TW-YunJheNeural` → `mpv`），失敗或斷網時自動降級至離線 `sherpa-onnx v2.0.4` + `matcha-icefall-zh-baker` + `vocos-22khz-univ.onnx`（→ `pw-play`）。
- **選配風扇降噪**：`overlay/etc/pipewire/pipewire.conf.d/90-rp6-rnnoise.conf` 新增 48 kHz **`RNNoise Denoiser Microphone`**（`rp6_rnnoise_source`），不更動原本預設麥克風來源。

<p align="center">
  <img src="docs/images/rp6-voice-dictation.png" width="760" alt="RP6 在 Agent 視窗上進行語音輸入錄音的實機截圖">
</p>

在桌面模式（`2.0×` 縮放）按住右上方 **`Start`** 鍵進行語音聽寫時的實機畫面，Agent 視窗上方會同步顯示 `Recording Started` 通知與底部的 Voxtype Quickshell 錄音 OSD（`gguf · SenseVoiceSmall-Q8_0.gguf`）。

## 架構與核心補丁

- **Userspace 基底**：乾淨 `pacstrap` + Omarchy 官方 aarch64（`edge`）套件庫
  - `[omarchy]`：`https://pkgs.omarchy.org/edge/$arch`
  - `[core]`/`[extra]`/`[alarm]`/`[aur]`：`https://arm-mirror.omarchy.org/$arch/$repo`
- **Kernel**：`RetroidPocket/linux`（`retroidpocket/v7.3`）疊加 `configs/kernel-rp6.fragment` 與 `patches/kernel/` 內的 **11 份已驗證補丁**（由 `scripts/02-build-kernel.sh` 自動冪等套用）：
  1. `0001-iommu-arm-smmu-qcom-add-sm8550-mdss-identity-domain.patch` — 加入 `qcom,sm8550-mdss` identity domain，避開 MDSS IOMMU context fault
  2. `0002-clk-qcom-dispcc-sm8550-enable-parent-for-mdp-rcg.patch` — 為 `disp_cc_mdss_mdp_clk_src` 啟用 `CLK_OPS_PARENT_ENABLE`
  3. `0003-drm-msm-dpu-reset-dsc-cmn-main-cnf-on-disable.patch` — 停用 DSC 1.2 時清除 `DSC_CMN_MAIN_CNF`
  4. `0004-drm-msm-dsi-reparent-byte-pixel-src-to-xo-on-disable.patch` — DSI 關閉時將 byte/pixel 時脈源切回 XO
  5. `0005-drm-msm-dsi-phy-7nm-init-pll-system-muxes-on-enable.patch` — 修復 Linux 7.3 回歸（`cb55f39bf7b1`），在啟用 PLL 時初始化 `REG_DSI_7nm_PHY_PLL_SYSTEM_MUXES`
  6. `0006-drm-panel-vtdr6130-align-rp6-init-with-armada.patch` — 對齊 Armada 的 Visionox VTDR6130 初始化序列與延遲
  7. `0007-arm64-dts-qcom-rp6-add-back-paddle-keys.patch` — 比照 Armada OS，把 M1/M2 做成 gpio-keys
  8. `0008-drm-msm-avoid-fault-coredump-deadlock-during-recovery.patch` — 修復 `recover_worker()` 與 `adreno_fault_handler()` 在 `gpu->lock`／`fault_coredump_done` 上的 AB-BA 死鎖
  9. `0009-drm-msm-free-crash-state-asynchronously.patch` — 將 `msm_gpu_crashstate_put()` 延後至 `system_dfl_wq` 非同步執行，避免 `dev_coredumpm()` 觸發 `gpu->lock` 遞迴死鎖
  10. `0010-HID-uhid-read-the-output-queue-under-qlock.patch` — 以 `uhid->qlock` 保護 `uhid->outq[uhid->tail]` 讀取，修正 SM8550 ARM64 使用 `deck-uhid` 時的 NULL dereference oops
  11. `0011-HID-steam-support-the-InputPlumber-steam-deck.patch` — 讓 `hid-steam` 綁定 InputPlumber 虛擬 Steam Deck ID（`28de:12f0`）
  - `qcs8550-retroidpocket-rp6.dts` 的面板電源仍不加 `regulator-boot-on`，冷開機一樣會完整斷電重置面板。0007 只加上背面按鍵的 gpio-keys。
- **音訊**：`RetroidPocket/audioreach-topology`（`retroidpocket/v1.0.5`）編譯 `SM8550-RetroidPocket-I2S-tplg.bin` + `RetroidPocket/alsa-ucm-conf`（`retroidpocket/v1.2.16`）的 SM8550 RetroidPocket UCM2 設定；搭配 `/etc/modules-load.d/rp6-audio.conf` 載入 `snd-soc-aw88166`。
- **Omarchy 開機保護**：遮蔽 `/etc/pacman.d/hooks/90-omarchy-boot-splash.hook` 與 `91-omarchy-initcpio-rebuild.hook` 至 `/dev/null`，並以 `overlay/etc/mkinitcpio.conf.d/zz-rp6-hooks.conf` 鎖定 `HOOKS` 與 `COMPRESSION="zstd"`，避免覆寫 RP6 GRUB／initramfs。

## 目錄結構

```text
omarchy-rp6/
├── .github/workflows/lint.yml         # 腳本、設定檔、PKGBUILD 與韌體防護 CI 檢查
├── docs/
│   ├── AGY-HANDOFF*.md                # 實機驗收紀錄與開發交接（英／繁／簡）
│   ├── omarchy-rp6-porting-plan*.md   # 完整移植規劃書（英／繁／簡）
│   ├── rp6-live-probe.txt             # 原廠／Armada OS 唯讀探測紀錄
│   ├── rp6-zh-voice-io-report.html    # 中文語音讀寫（STT／TTS）技術調研報告
│   ├── tested-games*.md               # 已測試 Steam 遊戲相容性名單（英／繁／簡）
│   └── images/                        # rp6-omarchy.png、rp6-launcher.png、rp6-agent-scale-{15x,2x}.png、rp6-voice-dictation.png、rp6-decky-{qam,doctor-panel,power-qam,power-panel}.png、rp6-osk-{split,center}-{en,zhuyin,array}.png 與 rp6-osk-candidates-{zhuyin,array}.png
├── configs/
│   ├── grub-rp6.cfg                   # 無損 UEFI GRUB 設定（含 Safe Debug）
│   ├── hyprland-rp6.lua               # Phase 2 獨立 Hyprland 0.57+ Lua 設定
│   ├── kernel-rp6.fragment            # RP6 / QCS8550 Kconfig 增補片段
│   ├── mkinitcpio-rp6.conf            # initramfs 必備模組
│   ├── pacman-rp6-edge.conf           # Omarchy aarch64 edge 套件庫設定
│   ├── omarchy-hypr/                  # Omarchy 4.6.3 掌機覆寫（monitors/input/looknfeel/autostart/bindings.lua）
│   └── polkit/                        # Polkit 規則（不放 overlay 以保留 0750 root:polkitd）
│       ├── 50-rp6-inputplumber.rules  # 授權 wheel/input 呼叫 InputPlumber LoadProfilePath 與 SetTargetDevices
│       ├── 50-rp6-networkmanager.rules # 授權 wheel 管理 NetworkManager
│       └── 50-rp6-suspend.rules        # 授權 wheel 執行 systemd 休眠
├── decky/
│   └── rp6-power-control/             # Decky 外掛：四檔效能、風扇覆寫與每遊戲獨立設定
├── overlay/
│   ├── etc/NetworkManager/
│   │   ├── conf.d/22-rp6-wifi-mac.conf # 關閉 ath12k 掃描 MAC 隨機化並設 dhcp-timeout=10
│   │   └── dispatcher.d/10-rp6-wifi-unpin-mac # Wi-Fi 連上後清除 Steam 鎖定的隨機 MAC
│   ├── etc/environment.d/
│   │   ├── 20-rp6-mesa-cache.conf    # 將 Mesa Turnip/Freedreno shader cache 擴增至 8G
│   │   └── 60-rp6-fex.conf           # 指向 RP6 FEX Turnip Graphics Provider
│   ├── etc/gamemode.ini              # 安全 GameMode 設定（僅調整 renice/ioprio，不覆寫 rp6-power-mode）
│   ├── etc/greetd/
│   │   ├── config.toml                # greetd 自動登入範本（由腳本套用實際帳號）
│   │   └── config-gamescope.toml      # Phase 5 Gamescope/桌面雙會話範本
│   ├── etc/inputplumber/              # RP6 裝置定義與桌面／手把／Gamescope 設定檔
│   ├── etc/mkinitcpio.conf.d/zz-rp6-hooks.conf
│   ├── etc/modprobe.d/rp6-hid-steam.conf # 為虛擬 deck-uhid 停用 hid-steam lizard mode
│   ├── etc/modules-load.d/
│   │   ├── rp6-audio.conf
│   │   └── rp6-gaming.conf           # 載入核心 ntsync 模組（Proton/Wine 10+）
│   ├── etc/nftables.d/rp6-mirror-only.nft # 限制 wayvnc TCP/5900 僅開放 USB-C 與 Tailscale
│   ├── etc/pipewire/
│   │   ├── pipewire.conf.d/90-rp6-rnnoise.conf # 選配 48 kHz RNNoise 虛擬麥克風來源
│   │   └── pipewire-pulse.conf.d/99-rp6-gaming-buffers.conf # 遊戲防爆音 PulseAudio 緩衝底限
│   ├── etc/sudoers.d/50-rp6-session-restart # 授權 wheel 呼叫 rp6-session-restart 切換會話
│   ├── etc/sysctl.d/99-rp6-zram.conf  # zram VM 調校（swappiness=180、page-cluster=0）
│   ├── etc/systemd/journald.conf.d/50-rp6-size.conf # 限制日誌 64M / 14day 保護 microSD
│   ├── etc/systemd/sleep.conf.d/10-rp6-s2idle.conf
│   ├── etc/systemd/system/
│   │   ├── NetworkManager.service.d/rp6-wifi-unpin-mac.conf # NM 啟動前清除舊 Wi-Fi MAC 鎖定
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
│   │   ├── 60-rp6-io-scheduler.rules # microSD Kyber 排程與 2048 KB read_ahead（略過 UFS）
│   │   ├── 60-rp6-ntsync.rules       # 允許一般使用者遊戲存取 /dev/ntsync
│   │   ├── 70-rp6-deck-uhid.rules     # 授與 28de:12f0 hidraw 的 input/uaccess 權限
│   │   ├── 90-rp6-backlight.rules
│   │   ├── 90-rp6-iio.rules
│   │   └── 99-rp6-gamepad.rules
│   ├── usr/lib/systemd/system-sleep/
│   │   ├── rp6-rgb-sleep              # s2idle 休眠前熄滅搖桿燈環並於喚醒後還原
│   │   └── rp6-s2idle-cpuidle         # s2idle 休眠／喚醒期間暫停 cpuidle state1
│   ├── usr/local/bin/                 # 掌機工具（rp6-backlight、rp6-fan-mode、rp6-fan-status、rp6-gamescope-session、rp6-ime-*、rp6-input-mode、rp6-keyboard-theme、rp6-mirror、rp6-osk-*、rp6-power-mode、rp6-powerbuttond、rp6-rgb、rp6-screen-off、rp6-session-*、rp6-tts、rp6-voice-*、steamos-session-select）
│   ├── usr/local/sbin/
│   │   ├── rp6-bt-bdaddr.sh           # 為 WCN7850 hci0 產生固定本地管理 BD_ADDR（含重試）
│   │   ├── rp6-fand                   # PWM 風扇曲線守護程式（3°C 遲滯與安全釋放）
│   │   ├── rp6-fex-mesa-setup         # 掛載 FEX x86_64/i686 Turnip + Freedreno overlay
│   │   ├── rp6-session-restart        # 安全停止 greetd、等待 compositor 釋放 DRM 後重啟
│   │   ├── rp6-usb-gadget.sh          # 建立 USB-C ECM debug 介面（172.16.42.1/24）
│   │   └── rp6-wifi-unpin-mac         # 移除 NM Wi-Fi 設定檔的 WCN7850 隨機開機 MAC 鎖定
│   └── usr/local/share/
│       ├── applications/              # rp6-gamescope-mode.desktop、rp6-screen-off.desktop、rp6-tts.desktop
│       ├── icons/rp6-screen-off.svg
│       └── rp6/                       # 主題 hook、Rime 注音設定、Voxtype 範本與 12 份 Squeekboard 版型
├── patches/
│   ├── kernel/                        # 11 份 RP6 實機驗證核心補丁
│   └── mangohud/                      # 10 份 MangoHud 0.8.4 補丁（Adreno msm_dpu、VRAM、qcom-battmgr-bat 與 20 Hz 重繪節流）
├── pkgbuilds/
│   ├── linux-omarchy-rp6/             # PKGBUILD + kernel-rp6.fragment 與 patches/kernel/* 符號連結
│   ├── mangohud-rp6/                  # PKGBUILD + patches/mangohud/* 符號連結
│   └── rp6-audio-config/PKGBUILD
└── scripts/
    ├── 00-probe-rp6.sh                # 唯讀探測運作中的 Armada OS（ssh rp6）
    ├── 01-extract-firmware.sh         # 提取專有韌體並寫入 SHA256SUMS
    ├── 02-build-kernel.sh             # 套用補丁並交叉編譯 kernel、modules 與 rp6.dtb
    ├── 03-build-audio.sh              # 編譯 AudioReach topology + UCM2
    ├── 04-build-sd-image.sh           # pacstrap + qemu-aarch64-static 產出 microSD .img
    ├── 05-flash-sd.sh                 # 含防呆確認的安全燒錄腳本
    ├── 06-sync-sd-boot.sh             # 離線同步 microSD 開機檔（輔助工具）
    ├── 07-rebuild-and-sync-sd.sh      # 重建核心並離線同步 microSD（輔助工具）
    ├── 09-usb-ssh-rp6.sh              # 設定主機 USB-C ECM（172.16.42.2/24）並連線 SSH
    ├── 11-finalize-rp6-phase1.sh      # Phase 1 清理暫存診斷與更新 GRUB/DTB
    ├── 12-phase2-bootstrap.sh         # 同步時間、連線 Wi-Fi 7、啟用 Omarchy edge 並安裝 Hyprland
    ├── 13-phase2-launch-hyprland.sh   # 透過 systemd-run 在 tty1 啟動/停止 Hyprland 測試
    ├── 14-phase2-test-input.sh        # evtest 驗證觸控／手把原始事件
    ├── 15-phase3-audio-bt.sh          # 載入/持久化 aw88166、安裝 PipeWire/WirePlumber/BlueZ
    ├── 16-phase3-bt-polish.sh         # 安裝 rtkit/upower、部署 rp6-bt-bdaddr 與音量亮度鍵
    ├── 17-phase3-omarchy-desktop.sh   # 保護開機 hook、安裝完整 Omarchy 4.6.3 與 greetd
    ├── 18-phase3-omarchy-polish.sh    # 補齊/驗證執行期套件、polkit、migration baseline 與重開機驗證
    ├── 19-phase4-expand-rootfs.sh     # 線上安全擴容 microSD OMARCHY_ROOT 至完整容量
    ├── 20-phase4-handheld-ux.sh       # OSK、InputPlumber 桌面模式、s2idle 輔助與風扇狀態
    ├── 21-phase4-steam-fex.sh         # 原生 4 KiB Steam + FEX-Emu（可選 RetroArch / PPSSPP）
    ├── 22-phase4-verify-peripherals.sh # DP Alt Mode、耳機／麥克風與 s2idle 檢查
    ├── 23-mirror-rp6.sh                # 透過 USB-C 或 Tailscale 按需啟用 wayvnc 鏡像
    ├── 24-phase4-voice-io.sh           # 中文語音讀寫（voxtype SenseVoice、rp6-tts、RNNoise）
    ├── 25-phase4-decky-agent-doctor.sh # 安裝 Decky Loader v4.0.0 ARM64 並部署 RP6 Agent Doctor 外掛
    ├── 26-phase5-gamescope-session.sh # 部署獨立 DRM Gamescope 遊戲模式雙會話切換
    ├── 27-phase5-decky-power-control.sh # 編譯並部署 RP6 Power Control Decky 外掛與 rp6-power-mode/rp6-rgb
    └── 28-phase5-gaming-polish.sh     # 部署 NTSync、shader cache、Pulse 緩衝、gamemode、電源鍵守護程式與 RGB
```

## 前置需求（x86_64 Arch / Omarchy 開發機）

```bash
sudo pacman -S --needed bc arch-install-scripts qemu-user-static cmake alsa-utils m4 dtc pahole flex bison openssl parted dosfstools btrfs-progs
```

交叉編譯器需提供 `aarch64-linux-gnu-gcc`（例如 Arch 的 `aarch64-linux-gnu-gcc` 或 Arm GNU Toolchain）。

## 完整建置與部署流程

> 所有連線腳本預設以目前開發機使用者 `$USER` 作為 RP6 帳號；若 RP6 上使用不同帳號，請在指令前加上 `RP6_USER=<username>`。

### Phase 1：建立與燒錄可開機 microSD 映像

確認 `ssh rp6` 可免密碼連上原廠／Armada OS 後執行：

```bash
# 1. 唯讀探測並更新 docs/rp6-live-probe.txt
./scripts/00-probe-rp6.sh

# 2. 從實機提取專有韌體至 firmware-staging/
./scripts/01-extract-firmware.sh --from-ssh rp6

# 3. 編譯 AudioReach 拓撲與 UCM2
./scripts/03-build-audio.sh

# 4. 交叉編譯 kernel、modules 與 qcs8550-retroidpocket-rp6.dtb
./scripts/02-build-kernel.sh

# 5. 建立 Phase 1 microSD 映像（預設 ext4，需要 Btrfs 可加 --fs btrfs）
#    --setup-user 會寫入 ~/.ssh/id_ed25519.pub 並互動設定帳號密碼（可搭配 --user <name>）
./scripts/04-build-sd-image.sh --setup-user

# 6. 先用 lsblk 確認目標 microSD 裝置，再安全寫入
./scripts/05-flash-sd.sh build/omarchy-rp6-phase1.img /dev/sdX
```

將 microSD 插回 RP6，按住 `VOL−` 進入原廠 UEFI 選單並從 microSD 啟動。

### Phase 2–5：在實機部署完整 Omarchy 4.6.3 桌面、擴容與遊戲模式

透過 USB-C 連接開發機與 RP6（`172.16.42.1`）後依序執行：

```bash
# Phase 2：時間同步、Wi-Fi 7 連線、Omarchy edge repo 與 Hyprland
./scripts/12-phase2-bootstrap.sh

# Phase 3A：AudioReach/aw88166 雙喇叭、PipeWire、Bluetooth 5.4、rtkit 與 upower
./scripts/15-phase3-audio-bt.sh
./scripts/16-phase3-bt-polish.sh

# Phase 3B：完整原生 Omarchy 4.6.3、greetd 自動登入、執行期套件與開機保護
./scripts/17-phase3-omarchy-desktop.sh
./scripts/18-phase3-omarchy-polish.sh --reboot

# Phase 4A：線上擴充 microSD OMARCHY_ROOT 至完整容量（支援 --dry-run 與 --host <ip>）
./scripts/19-phase4-expand-rootfs.sh

# Phase 4B–5 已部署在這台機器上。尚未完成：調整風扇曲線
# 以及 DP／耳機檢查。
# ./scripts/20-phase4-handheld-ux.sh
# ./scripts/21-phase4-steam-fex.sh
# ./scripts/22-phase4-verify-peripherals.sh --host <wifi-ip>
# ./scripts/24-phase4-voice-io.sh --host rp6
# ./scripts/25-phase4-decky-agent-doctor.sh --host rp6
# ./scripts/26-phase5-gamescope-session.sh --host rp6
```

## 重要安全提醒與致謝

- **禁止寫入內部儲存**：RP6 尚無公開 QFIL/EDL 救磚包；請勿寫入內部 UFS、`abl_a` 或 `abl_b`。
- **不含專有韌體**：`firmware-staging/`、`build/`、`repo/` 與 `*.mbn`/`*.bin`/`*.tlv`/`*.fw`/`*.tplg`/`*.img` 皆已列入 `.gitignore`，請務必自行從裝置提取。
- **切勿公開分享個人化映像**：使用 `--setup-user` 產生的 `.img` 會包含您的 SSH 公鑰與密碼雜湊。
- **致謝**：[Omarchy](https://github.com/omacom/omarchy)、[RetroidPocket](https://github.com/RetroidPocket)、Armada OS / ROCKNIX 社群與 Arch Linux ARM。

## 授權

本倉庫之腳本、設定檔、PKGBUILDs 與文件採 [MIT License](LICENSE)；`patches/kernel/` 內的核心補丁依 Linux 核心採 GPL-2.0 授權。所引用之上游專案與專有韌體仍適用其各自授權條款。
