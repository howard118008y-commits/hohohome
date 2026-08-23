#!/usr/bin/env python3
"""
waifu2x_infer.py — 動漫/插畫放大 (waifu2x / nunif) 驅動程式。
屬於 photo-4k skill 的「動漫模式」。由 anime-upscale.sh 呼叫，也可獨立使用。

用法:
  python waifu2x_infer.py -i input.png -o out.png [-s 4] [-w 3840] [-n 1] [--style art]

- 使用 nunif 的 torch.hub Python API（模型會快取到 ~/.cache/torch/hub）。
- -s 放大倍率 (2 或 4)；-w 目標寬度 (預設 4K=3840)，0=不鎖定。
- -n 降噪等級 -1(不降噪) / 0-3；插畫掃描或壓縮痕跡明顯時調高。
- 有 CUDA 自動用 GPU，否則 CPU（較慢但可用）。
"""
import argparse
import glob
import os
import sys

HUB_REPO = "nagadomi/nunif:master"
EXTS = ("*.jpg", "*.jpeg", "*.png", "*.webp", "*.bmp",
        "*.JPG", "*.JPEG", "*.PNG", "*.WEBP")


def log(*a):
    print(*a, flush=True)


def nunif_local_dir():
    """setup-waifu2x.sh 放置的本地 nunif clone；不存在時回傳 None。"""
    base = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    d = os.environ.get("UPSCAYL_NUNIF") or os.path.join(base, "upscayl", "nunif")
    return d if os.path.isfile(os.path.join(d, "hubconf.py")) else None


def load_model(torch, style, method, noise, tile, use_gpu):
    """優先用本地 clone（source='local'），否則退回 GitHub。

    torch.hub 從 GitHub 載入時會呼叫 api.github.com 驗證是否為 fork，
    該 API 常因未授權而回 403；本地載入可完全繞開，GitHub 路徑則以
    skip_validation=True 略過該檢查。
    """
    kwargs = dict(model_type=style, method=method, noise_level=noise,
                  tile_size=tile, amp=use_gpu, trust_repo=True)
    local = nunif_local_dir()
    if local:
        log(f"  ↓ 從本地 nunif 載入: {local}")
        return torch.hub.load(local, "waifu2x", source="local", **kwargs)
    log("  ↓ 從 GitHub 載入 nunif（未找到本地 clone）...")
    return torch.hub.load(HUB_REPO, "waifu2x", skip_validation=True, **kwargs)


def pick_method(scale, noise_level):
    """依倍率與降噪等級選出 nunif 的 method 名稱。"""
    if scale == 1:
        if noise_level < 0:
            raise SystemExit("🚨 -s 1 時必須指定 -n 0..3（純降噪）")
        return "noise"
    base = f"scale{scale}x"
    return base if noise_level < 0 else f"noise_{base}"


def collect_inputs(src):
    if os.path.isdir(src):
        return sorted(sum([glob.glob(os.path.join(src, e)) for e in EXTS], []))
    return [src]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("-i", "--input", required=True, help="輸入檔或資料夾")
    ap.add_argument("-o", "--output", required=True, help="輸出檔或資料夾")
    ap.add_argument("-s", "--scale", type=int, default=4, choices=(1, 2, 4),
                    help="放大倍率")
    ap.add_argument("-w", "--width", type=int, default=3840,
                    help="目標寬度(4K=3840)；0=不鎖定")
    ap.add_argument("-n", "--noise", type=int, default=1,
                    choices=(-1, 0, 1, 2, 3), help="降噪等級，-1=不降噪")
    ap.add_argument("--style", default="art",
                    choices=("art", "art_scan", "photo"),
                    help="模型風格：art=插畫, art_scan=掃描稿, photo=照片")
    ap.add_argument("--tile", type=int, default=256, help="tile 大小")
    ap.add_argument("--tta", action="store_true", help="TTA 模式(更慢、品質略好)")
    args = ap.parse_args()

    import torch
    from PIL import Image

    method = pick_method(args.scale, args.noise)
    use_gpu = torch.cuda.is_available()
    device = "cuda" if use_gpu else "cpu"
    log(f"▶ 動漫模式 | 裝置={'GPU(CUDA)' if use_gpu else 'CPU'} | "
        f"模型={args.style} | method={method} | 降噪={args.noise}")

    files = collect_inputs(args.input)
    if not files:
        raise SystemExit("🚨 找不到輸入影像")

    if os.path.isdir(args.input):
        os.makedirs(args.output, exist_ok=True)
        out_is_dir = True
    else:
        out_is_dir = os.path.isdir(args.output)

    # 注意：CPU 上 FP16(amp) 沒有效益且可能不支援，故 amp 僅在 GPU 開啟
    model = load_model(torch, args.style, method, args.noise,
                       args.tile, use_gpu).to(device)

    for f in files:
        try:
            im = Image.open(f).convert("RGB")
        except Exception as e:
            log(f"  跳過（無法讀取 {f}）: {e}")
            continue

        out = model.infer(im, tta=args.tta)

        # 鎖定到目標寬度 (4K)
        if args.width and args.width > 0 and out.width != args.width:
            nh = round(out.height * args.width / out.width)
            resample = (Image.LANCZOS if args.width > out.width else Image.BOX)
            out = out.resize((args.width, nh), resample)

        if out_is_dir:
            base = os.path.splitext(os.path.basename(f))[0]
            dst = os.path.join(args.output, base + "_4k.png")
        else:
            dst = args.output
        out.save(dst)
        log(f"✓ 完成: {dst}  ({out.width}x{out.height})")


if __name__ == "__main__":
    main()
