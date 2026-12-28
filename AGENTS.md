# Repository Guidelines

本專案將 Omarchy 移植到 Retroid Pocket 6（RP6）。所有開機變更都應保留原廠 UEFI 與 microSD 雙系統流程，禁止寫入內部 `abl_a` 或 `abl_b` 分割區。

## 專案結構

- `scripts/` 包含實機探測、韌體擷取、交叉編譯、映像製作與燒錄腳本。
- `configs/` 存放核心設定片段、mkinitcpio、GRUB、pacman 與 Hyprland 設定。
- `overlay/` 依目標根檔案系統排列。新增 systemd 服務時，放在 `overlay/etc/systemd/system/`。
- `pkgbuilds/<套件名>/PKGBUILD` 定義核心與音訊套件。移植規劃與實機探測紀錄放在 `docs/`。

## 開發與建置

在 x86_64 Omarchy 主機依 `README.md` 備妥工具鏈，確認 `ssh rp6` 可連線後，從專案根目錄執行。

1. `./scripts/00-probe-rp6.sh` 唯讀探測 Armada OS。提交前檢查 `docs/rp6-live-probe.txt` 的差異。
2. `./scripts/01-extract-firmware.sh --from-ssh rp6` 擷取韌體並產生 SHA256SUMS。
3. `./scripts/03-build-audio.sh` 建置 AudioReach 拓撲與 UCM2 設定。
4. `./scripts/02-build-kernel.sh` 交叉編譯核心、模組與 RP6 裝置樹。
5. `./scripts/04-build-sd-image.sh` 建立 microSD 映像。需要 Btrfs 時加上 `--fs btrfs`。

請勿提交 `firmware-staging/`、`build/`、`repo/`、專有韌體或磁碟映像。

## 程式風格與命名

Bash 腳本使用兩個空格縮排，啟用 `set -euo pipefail`，路徑變數展開時加上雙引號。流程腳本沿用兩位數前綴與小寫連字號命名，例如 `02-build-kernel.sh`。

## 實機與 Hyprland 慣例

- RP6 桌面模式 `Start` 鍵經 InputPlumber（`overlay/etc/inputplumber/profiles/rp6-desktop.yaml`）送出 `KeyF14`，在 XKB `us` 下對應 `XF86Launch5`，故 `configs/omarchy-hypr/bindings.lua` 須以 `o.bind_hold("XF86Launch5", ...)` 綁定 Push-to-Talk。
- `aarch64` `voxtype-bin 1.4.0` 不附 Vulkan，應維持純 CPU；使用 `[gguf]`（如 `SenseVoiceSmall-Q8_0.gguf`）時必須顯式設定 `architecture = "sensevoice"`，中文後處理僅執行一次 `opencc -c s2twp.json`。

## 驗證方式

目前未設定自動測試框架或覆蓋率門檻。先逐檔檢查 Bash 語法，再重新建置受影響的產物。

```bash
for file in scripts/*.sh overlay/usr/local/sbin/*.sh pkgbuilds/*/PKGBUILD; do
  bash -n "$file" || break
done
git diff --check
```

開機相關變更需在實機驗證。執行 `05-flash-sd.sh` 前，先用 `lsblk` 核對 microSD 的型號與容量，燒錄會覆寫整張卡。按住 VOL− 進入原廠 UEFI，確認能從 microSD 啟動並掛載根檔案系統。

## Commit 與 Pull Request

沿用 Git 紀錄的英文祈使句，指出動作與範圍，例如 `Trim desktop-only modules`。PR 請說明動機、受影響的建置步驟、驗證指令與結果。有相關 issue 時附上連結，未做實機驗證時明確註記。
