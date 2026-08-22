#!/usr/bin/env python3
"""
gfpgan_infer.py — 人像修復 + 放大 (GFPGAN + Real-ESRGAN 背景) 驅動程式。
屬於 photo-4k skill 的「人像模式」。由 face-upscale.sh 呼叫，也可獨立使用。

用法:
  python gfpgan_infer.py -i input.jpg -o out.png [-s 4] [-w 3840] [-v 1.4] [--weight 0.5]

- 臉部用 GFPGAN 修復，背景用 Real-ESRGAN 放大。
- -s 放大倍率；-w 若指定，最後縮放到該寬度 (預設 4K=3840)。
- 有 CUDA 自動用 GPU，否則 CPU（較慢）。
"""
import argparse, os, sys, glob, urllib.request

MODEL_URLS = {
    "1.4": "https://github.com/TencentARC/GFPGAN/releases/download/v1.3.0/GFPGANv1.4.pth",
    "1.3": "https://github.com/TencentARC/GFPGAN/releases/download/v1.3.0/GFPGANv1.3.pth",
}
REALESRGAN_URL = ("https://github.com/xinntao/Real-ESRGAN/releases/download/"
                  "v0.1.0/RealESRGAN_x4plus.pth")


def log(*a):
    print(*a, flush=True)


def ensure_weight(url, cache_dir):
    os.makedirs(cache_dir, exist_ok=True)
    dst = os.path.join(cache_dir, os.path.basename(url))
    if not os.path.exists(dst):
        log(f"  ↓ 下載權重: {os.path.basename(url)}")
        urllib.request.urlretrieve(url, dst)
    return dst


def build_bg_upsampler(use_gpu, cache_dir):
    """Real-ESRGAN 背景放大器；失敗則回傳 None（僅修臉、背景走簡單放大）。"""
    try:
        from realesrgan import RealESRGANer
        from basicsr.archs.rrdbnet_arch import RRDBNet
        model = RRDBNet(num_in_ch=3, num_out_ch=3, num_feat=64,
                        num_block=23, num_grow_ch=32, scale=4)
        mp = ensure_weight(REALESRGAN_URL, cache_dir)
        return RealESRGANer(scale=4, model_path=mp, model=model,
                            tile=400, tile_pad=10, pre_pad=0, half=use_gpu)
    except Exception as e:
        log(f"  ⚠ 背景放大器停用（改用內建縮放）: {e}")
        return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("-i", "--input", required=True, help="輸入檔或資料夾")
    ap.add_argument("-o", "--output", required=True, help="輸出檔或資料夾")
    ap.add_argument("-s", "--scale", type=int, default=4, help="放大倍率")
    ap.add_argument("-w", "--width", type=int, default=3840,
                    help="目標寬度(4K=3840)；0=不鎖定")
    ap.add_argument("-v", "--version", default="1.4", choices=list(MODEL_URLS))
    ap.add_argument("--weight", type=float, default=0.5,
                    help="GFPGAN 保真權重 0-1（越高越貼近原臉）")
    args = ap.parse_args()

    import cv2
    import torch
    from gfpgan import GFPGANer

    cache_dir = os.path.expanduser("~/.cache/upscayl/gfpgan-weights")
    use_gpu = torch.cuda.is_available()
    log(f"▶ 人像模式 | 裝置={'GPU(CUDA)' if use_gpu else 'CPU'} | "
        f"GFPGAN v{args.version} | 倍率x{args.scale}")

    bg = build_bg_upsampler(use_gpu, cache_dir)
    model_path = ensure_weight(MODEL_URLS[args.version], cache_dir)
    restorer = GFPGANer(model_path=model_path, upscale=args.scale,
                        arch="clean", channel_multiplier=2, bg_upsampler=bg)

    # 收集輸入
    if os.path.isdir(args.input):
        files = sorted(sum([glob.glob(os.path.join(args.input, e))
                            for e in ("*.jpg", "*.jpeg", "*.png", "*.webp",
                                      "*.JPG", "*.PNG")], []))
        os.makedirs(args.output, exist_ok=True)
        out_is_dir = True
    else:
        files = [args.input]
        out_is_dir = os.path.isdir(args.output)

    if not files:
        log("🚨 找不到輸入影像"); sys.exit(1)

    for f in files:
        img = cv2.imread(f, cv2.IMREAD_COLOR)
        if img is None:
            log(f"  跳過（無法讀取）: {f}"); continue
        _, _, restored = restorer.enhance(
            img, has_aligned=False, only_center_face=False,
            paste_back=True, weight=args.weight)
        if restored is None:
            restored = img

        # 鎖定到目標寬度 (4K)
        if args.width and args.width > 0:
            h, w = restored.shape[:2]
            if w != args.width:
                nh = round(h * args.width / w)
                interp = cv2.INTER_LANCZOS4 if args.width > w else cv2.INTER_AREA
                restored = cv2.resize(restored, (args.width, nh), interpolation=interp)

        if out_is_dir:
            base = os.path.splitext(os.path.basename(f))[0]
            dst = os.path.join(args.output, base + "_4k.png")
        else:
            dst = args.output
        cv2.imwrite(dst, restored)
        log(f"✓ 完成: {dst}  ({restored.shape[1]}x{restored.shape[0]})")


if __name__ == "__main__":
    main()
