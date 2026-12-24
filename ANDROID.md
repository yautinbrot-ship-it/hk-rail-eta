# 全香港鐵路實時ETA — Android 殼與構建說明

Package: `com.yautin.hkrail` · App 名稱：全香港鐵路實時ETA · 純 WebView 殼，無收費、無額外權限（只有 INTERNET）。

## 檔案清單

| 檔案 | 用途 |
|---|---|
| `android/MainActivity.java` | WebView 殼：載入 `file:///android_asset/index.html`、開 JavaScript / DOM storage、連結留在 app 內（非 http/file scheme 交系統開）、返回鍵行 `canGoBack` |
| `android/AndroidManifest.xml` | package / label / INTERNET 權限 / MainActivity（exported, MAIN+LAUNCHER）；API 全 https，所以冇開 cleartext |
| `android/build.sh` | 手搓構建：aapt2 → javac → d8 → bundletool，出 `dist/app.aab` + `dist/app-test.apk` |
| `android/make_icon.py` | 用 Pillow 生成 launcher 圖示（列車頭造型）到 `android/res/mipmap-*` 同 repo 根 `icon-512.png`（生成物，不入 repo 亦可，CI 會重生） |
| `.github/workflows/build.yml` | GitHub Actions：**Build Android APK & AAB** |

構建時 `build.sh` 會將 repo 根目錄嘅 `index.html`（必要）、`manifest.json`、`icon-512.png`/`icon.png`/`icon-192.png`（有的話）同 `images/`（有的話）複製入 AAB/APK 嘅 assets 根目錄。

## 構建保證（吸取之前項目教訓）

- `build.sh` 用 `set -euo pipefail`，**javac / d8 嘅輸出唔會被 `|| true` 或 grep 吞走**——編譯出錯即刻停，唔會再出現「build 成功但 APK 入面冇 MainActivity」嘅黑屏包。
- 出貨前有兩重 `dexdump` 驗證：dex 入面同最終 APK 入面都必須搵到 `com/yautin/hkrail/MainActivity`，搵唔到就 exit 1。
- 已喺本地用假 index.html 做過冒煙測試：正式金鑰同臨時金鑰兩條路都出到 `BUILD_OK`。

## CI 點觸發

Workflow 名：**Build Android APK & AAB**

- Push 去 `main`，且改動路徑包括 `index.html`、`android/**` 或 `.github/workflows/build.yml`；或
- GitHub 頁面 Actions → 揀個 workflow → **Run workflow**（workflow_dispatch）。

產出兩個 artifacts：`hkrail-aab`（`dist/app.aab`）同 `hkrail-apk`（`dist/app-test.apk`）。

## 簽名金鑰

- 正式金鑰喺**本機** `~/workspace/hk-rail-eta-build/release.jks`（alias `hkrail`，RSA 2048，有效 10,000 日，CN=YauTin Studio），密碼喺同目錄 `keystore-password.txt`（權限 600）。**兩樣都唔好入 repo、唔好分享個目錄。**
- 憑證 SHA-256 指紋：`0E:2A:53:2D:2B:5A:11:4A:38:10:6A:12:1B:BB:4E:65:0F:39:8C:EE:54:F1:01:6A:92:DD:2A:04:14:90:0B:14`
- `build.sh` 簽名來源（優先序）：環境變數 `KS_PATH`/`KS_PASS`/`KS_ALIAS` → `android/release.jks`（+ `KS_PASS`）→ 都冇就自動生成**臨時金鑰**，並喺 log 大字警告「臨時簽名，只供試裝」——臨時簽名嘅包**唔可以**上 Play。

### 將正式金鑰設做 GitHub Secrets（令 CI 出到可上架嘅包）

1. 喺本機將金鑰轉 base64（一行，唔好將輸出貼去任何聊天/文件）：
   ```bash
   base64 -w0 ~/workspace/hk-rail-eta-build/release.jks > /tmp/hkrail-ks.b64
   ```
2. GitHub repo → Settings → Secrets and variables → Actions → New repository secret，開三個：
   - `HKRail_KEYSTORE_BASE64`：貼上 `/tmp/hkrail-ks.b64` 嘅內容
   - `KEYSTORE_PASSWORD`：金鑰密碼（即 `keystore-password.txt` 內容）
   - `KEY_ALIAS`：`hkrail`
3. 用完即刪本機暫存：`rm /tmp/hkrail-ks.b64`
4. 之後 CI 會自動用正式金鑰簽名；冇 set secrets 時 CI 會用臨時金鑰（workflow 會出 warning）。

## 本地構建指令

```bash
cd ~/workspace/hk-rail-eta
export ANDROID_HOME=~/android-sdk
export JAVA_HOME=~/jdk21
export KS_PATH=~/workspace/hk-rail-eta-build/release.jks
export KS_PASS="$(cat ~/workspace/hk-rail-eta-build/keystore-password.txt)"
export KS_ALIAS=hkrail
bash android/build.sh
# 產出：dist/app.aab（上 Play）+ dist/app-test.apk（真機試裝）
```

唔 set `KS_*` 都行到，但會用臨時金鑰，只可試裝。
