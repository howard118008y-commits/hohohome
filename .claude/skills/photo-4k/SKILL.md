---
name: photo-4k
description: 把照片用 AI 放大到 4K 畫質（基於 Upscayl / Real-ESRGAN ncnn）。當使用者想要放大、超解析、提升照片解析度、把圖片變清晰、做成 4K/高清，或提到 upscayl、realesrgan、super resolution 時使用。Upscale photos to 4K using Upscayl's Real-ESRGAN ncnn engine.
---

# 照片 4K 放大 Skill (Photo 4K Upscaler)

用 [Upscayl](https://github.com/upscayl/upscayl) 的 AI 引擎（Real-ESRGAN ncnn / Vulkan）把照片放大、超解析到 **4K（3840 寬）** 或指定倍率，支援單張與整個資料夾批次處理。

## 何時使用

當使用者要求：放大照片、提升解析度、超解析 (super resolution)、把模糊照片變清晰、輸出 4K/高清圖、或直接點名 upscayl / realesrgan。

## 前置需求（第一次使用先安裝）

這個 skill 需要 Upscayl 的命令列二進位檔 `upscayl-bin` 以及模型檔。若尚未安裝，先執行：

```bash
.claude/skills/photo-4k/scripts/setup-upscayl.sh
```

它會：
1. 從 [`upscayl/upscayl-ncnn`](https://github.com/upscayl/upscayl-ncnn) releases 下載對應平台的 `upscayl-bin`。
2. 從 upscayl repo 下載預設模型（`upscayl-standard-4x` 等）到 `~/.cache/upscayl/models`。

驗證安裝：

```bash
UPSCAYL_BIN="$(command -v upscayl-bin || echo ~/.cache/upscayl/bin/upscayl-bin)"; "$UPSCAYL_BIN" 2>&1 | head -20
```

> 若使用者本機已安裝 Upscayl 桌面版，二進位檔通常在 app 安裝目錄；可用 `UPSCAYL_BIN` 環境變數指定。

## 使用方式

主腳本：`.claude/skills/photo-4k/scripts/upscale-4k.sh`

```bash
# 單張 → 預設放大到 4K 寬 (3840px)
.claude/skills/photo-4k/scripts/upscale-4k.sh input.jpg output.png

# 指定模型與品質
.claude/skills/photo-4k/scripts/upscale-4k.sh -n ultrasharp-4x input.jpg out.png

# 固定 4 倍放大（不鎖定 4K 寬）
.claude/skills/photo-4k/scripts/upscale-4k.sh -s 4 --no-4k input.jpg out.png

# 批次：整個資料夾
.claude/skills/photo-4k/scripts/upscale-4k.sh ./photos ./photos_4k
```

### 參數

| 參數 | 說明 | 預設 |
|------|------|------|
| `-n, --model <name>` | 模型名稱 | `upscayl-standard-4x` |
| `-s, --scale <2\|3\|4>` | 放大倍率 | `4` |
| `-w, --width <px>` | 目標輸出寬度（鎖定到此寬）| `3840`（4K）|
| `--no-4k` | 不鎖定 4K 寬，改用 `-s` 倍率 | — |
| `-f, --format <png\|jpg\|webp>` | 輸出格式 | `png` |
| `-t, --tile <n>` | tile 大小（記憶體不足時調小，如 100）| 自動 |
| `-g, --gpu <id>` | GPU 編號（CPU 模式用 `-1`）| 自動 |
| `-x` | TTA 模式（更慢、品質略好）| 關 |

### 可用模型

都是 4x 模型，差別在風格與銳利度：

- `upscayl-standard-4x`（預設，通用照片）
- `ultrasharp-4x`、`ultramix-balanced-4x`（更銳利 / 平衡）
- `remacri-4x`、`high-fidelity-4x`（保留細節）
- `digital-art-4x`（插畫 / 動漫風）
- `upscayl-lite-4x`（最快、品質略低）

## 運作原理

`upscale-4k.sh` 組出 Upscayl 的 CLI 呼叫，等同：

```bash
upscayl-bin -i input.jpg -o out.png -n upscayl-standard-4x -m <models_dir> -w 3840 -f png
```

- `-w 3840` 讓輸出鎖定 4K UHD 寬度（高度依比例縮放）。
- 若給 `--no-4k`，改用 `-s` 倍率（例如 4x）。
- 輸入是資料夾時自動走批次模式（`-i indir -o outdir`）。

## 注意事項

- 第一次跑請先 `setup-upscayl.sh`，否則找不到二進位檔/模型。
- **需要 Vulkan**：引擎走 Vulkan。若出現 `vkCreateInstance failed` / `Invalid GPU Device`，表示沒有可用的 Vulkan 裝置。
  - 有獨顯/內顯：安裝對應 GPU 驅動即可。
  - 純 CPU / 無 GPU 環境：安裝軟體 Vulkan（Mesa lavapipe）即可跑（較慢），例如 Ubuntu：
    `sudo apt-get install -y mesa-vulkan-drivers libvulkan1`（用 `vulkaninfo --summary` 確認出現 `llvmpipe` 裝置）。
- 模型檔很大（單一模型約 33MB），不會進 git，由 setup 腳本另外下載。
- `-w` 自訂寬度是 Upscayl 版二進位檔 (`upscayl-bin`) 的功能；若用上游原版 `realesrgan-ncnn-vulkan` 不支援 `-w`，請改用 `--no-4k` 走倍率模式。
