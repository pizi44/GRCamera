# GR Film Cam — 理光 GR 濾鏡可安裝 iOS 專業相機專案

本專案完整提供**兩種可安裝於 iPhone (iOS) 的版本**，並共用同一套理光 **Ricoh GR III / IIIx** 底片模擬參數、`.cube` 3D LUT 引擎與 EXIF 相框規範：

| 版本 | 目錄 | 特點與安裝方式 |
| --- | --- | --- |
| **iOS PWA 網頁相機 App** | [`pwa/`](./pwa) | **免 Mac、免 Xcode、免開發者帳號**。透過 iPhone Safari「加入主畫面」即可安裝為全螢幕離線 App，內建 WebGL 即時濾鏡、`.cube` 3D LUT、相片匯入修圖、IndexedDB 底片相簿與 GR 相框匯出。 |
| **原生 SwiftUI + Metal iOS 專案** | [`ios/`](./ios) | **真正硬體級專業相機**：AVFoundation 手動快門速度、ISO、曝光補償 EV、白平衡色溫、**Snap Focus 實體對焦距離鎖定**、**RAW (DNG) + HEIF 雙拍**、CoreMotion 電子水平儀與 Core Image + Metal 即時運算。 |

---

## 核心功能

1. **12 款經典理光 GR 底片模擬濾鏡**
   - `POS` 正片（Positive Film）
   - `NEG` 負片（Negative Film）
   - `Hi-BW` 高對比黑白（Hi-Contrast B&W，致敬森山大道）
   - `BLB` 漂白效果（Bleach Bypass）
   - `RET` 復古底片（Retro）
   - `CN-Y` 電影黃（Cinema Yellow）
   - `CN-G` 電影綠（Cinema Green）
   - `CRP` 負沖正片（Cross Process）
   - `HMN` 硬調單色（Hard Monotone）
   - `SMN` 柔調單色（Soft Monotone）
   - `VIV` 鮮豔（Vivid）
   - `STD` 標準（Standard）
   - 支援 14 項即時微調參數：EV、對比、亮部、暗部、清晰度 Clarity、飽和度、鮮豔度、色溫、色調、褪色 Fade、底片顆粒 Grain、鏡頭暗角 Vignette、高光暈影 Halation、色相微偏。

2. **自訂 `.cube` 3D LUT 即時運算**
   - PWA 與 iOS 原生版皆內建純本地 `.cube` 解析器，支援匯入達芬奇 / Lightroom / 社群分享的 3D LUT，並可調整混合強度。
   - 隨專案附贈兩組 17³ `.cube` 範例：`GR_Positive_Film.cube`、`GR_Teal_Amber_Night.cube`。

3. **專業街拍構圖與控制**
   - 焦段裁切：`28mm`（GR III）/ `40mm`（GR IIIx）/ `50mm`
   - 畫面比例：`3:2` / `4:3` / `1:1` / `16:9` / `65:24 XPAN`
   - 構圖格線：九宮格、黃金比例、十字準星、方框參考
   - 電子水平儀（iOS 陀螺儀實測）與前後原圖對比滑桿
   - Snap Focus 泛焦距離切換（`AF` / `1m` / `1.5m` / `2m` / `2.5m` / `5m` / `∞`）

4. **GR 風格 EXIF 相框與底片日期浮水印**
   - 經典白框、暗房黑框、策展資訊欄、底片日期框
   - 可自訂機型標記（`RICOH GR III` / `GR IIIx`）與地點備註
   - 可選右下角復古橘光日期戳記（`'26 12 24`）

5. **自訂配方管理（JSON 匯出 / 匯入）**
   - 可將調校好的參數另存為自訂濾鏡，或匯出成 `.json` 配方檔與朋友分享。

---

## 安裝方式 1：iOS PWA（最快速，立即安裝）

1. 將 `pwa/` 目錄部署至任意支援 HTTPS 的靜態託管（例如 **GitHub Pages**、**Cloudflare Pages**、**Vercel** 或 **Netlify**）。
2. 在 **iPhone Safari** 開啟該網址。
3. 點擊底部工具列的 **「分享」** 圖示 → 選擇 **「加入主畫面」** → 點擊 **「新增」**。
4. iPhone 桌面會出現霧黑 GR 鏡頭圖示，點開即為全螢幕獨立 App（支援離線快取）。

---

## 安裝方式 2：原生 SwiftUI iOS App（Mac + Xcode）

1. 安裝 [XcodeGen](https://github.com/yonaskolb/XcodeGen)（`brew install xcodegen`）。
2. 產生 Xcode 專案並開啟：
   ```bash
   cd ios
   xcodegen generate
   open GRCamera.xcodeproj
   ```
3. 在 Xcode 的 **Signing & Capabilities** 選擇您的 Apple ID / Developer Team。
4. 連接 iPhone，選擇實機目標並按下 **Run (⌘R)** 即可安裝。

---

## 安裝方式 3：免 Mac 自動打包 `.ipa`（GitHub Actions）

專案已內建 [`.github/workflows/ios-build.yml`](./.github/workflows/ios-build.yml)：
1. 將本專案推送至您的 GitHub 儲存庫。
2. 至 GitHub → **Actions** → 執行 **Build iOS GRCamera (Unsigned IPA)**。
3. 完成後下載 Artifact `GRCamera-iOS-IPA`（內含 `GRCamera-unsigned.ipa`）。
4. 使用 **AltStore**、**SideStore** 或 **Sideloadly** 簽署安裝至 iPhone。

---

## 目錄結構

```text
GRCamera/
├── pwa/                         # 可立即安裝的 iOS PWA 網頁相機 App
│   ├── index.html
│   ├── manifest.webmanifest
│   ├── sw.js                    # 離線 Service Worker
│   ├── css/styles.css
│   ├── js/
│   │   ├── presets.js           # 12 款 GR 預設配方與相機規格
│   │   ├── cube-lut.js          # .cube 3D LUT 解析與 2D Atlas 轉換
│   │   ├── webgl-engine.js      # 即時 WebGL GLSL 濾鏡引擎
│   │   ├── frame-renderer.js    # GR EXIF 相框與日期浮水印
│   │   ├── storage.js           # IndexedDB 相簿與配方儲存
│   │   └── app.js               # 互動控制器
│   ├── luts/                    # 內建範例 .cube LUT
│   └── assets/                  # 圖示與範例街拍照片
├── ios/                         # 原生 SwiftUI + Metal / Core Image 專案
│   ├── project.yml              # XcodeGen 設定檔
│   └── GRCamera/
│       ├── App/GRCameraApp.swift
│       ├── Models/FilmPreset.swift
│       ├── Filters/
│       │   ├── CubeLUTParser.swift
│       │   └── GRFilterEngine.swift
│       ├── Camera/
│       │   ├── CameraManager.swift
│       │   └── FrameRenderer.swift
│       ├── Views/
│       │   ├── MetalPreviewView.swift
│       │   ├── CameraView.swift
│       │   └── RecipeEditorSheet.swift
│       └── Resources/           # Info.plist、AppIcon、sample、.cube
└── .github/workflows/
    └── ios-build.yml            # GitHub Actions macOS 自動建置 .ipa
```
