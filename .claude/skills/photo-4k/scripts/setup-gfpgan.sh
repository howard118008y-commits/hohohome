#!/usr/bin/env bash
#
# setup-gfpgan.sh — 安裝「人像模式」需要的 Python 環境 (GFPGAN + Real-ESRGAN)。
#
# 建立獨立 venv 於 ~/.cache/upscayl/gfpgan-venv，安裝 PyTorch/gfpgan/realesrgan，
# 並修正 basicsr 對新版 torchvision 的相容性問題。
#
# 用法:
#   setup-gfpgan.sh          # CPU 版 PyTorch（可攜、較慢）
#   setup-gfpgan.sh --gpu    # CUDA 版 PyTorch（需 NVIDIA GPU）
#
set -euo pipefail
source "$(cd "$(dirname "$0")" && pwd)/_venv.sh"

VENV="$(upscayl_venv_path)"
GPU=0
for a in "$@"; do case "$a" in --gpu) GPU=1;; -h|--help) sed -n '2,12p' "$0"|sed 's/^# \{0,1\}//'; exit 0;; esac; done

PY="$VENV/bin/python"
if [[ -x "$PY" ]]; then
  echo "▶ 沿用既有環境: $VENV"
else
  echo "▶ 建立 venv: $VENV"
  python3 -m venv "$VENV"
  PY="$VENV/bin/python"
fi
"$PY" -m pip install -q --upgrade pip wheel

if ! "$PY" -c "import torch" >/dev/null 2>&1; then
  echo "▶ 安裝 PyTorch ($([ $GPU -eq 1 ] && echo CUDA || echo CPU)) ..."
  if [ $GPU -eq 1 ]; then
    "$PY" -m pip install -q torch torchvision
  else
    # 優先用 PyTorch CPU 索引；若該站被網路政策封鎖(403)，退回 PyPI 的 wheel（CPU 亦可跑）
    "$PY" -m pip install -q torch torchvision --index-url https://download.pytorch.org/whl/cpu \
      || { echo "  ⚠ CPU 索引不可用，改用 PyPI wheel"; "$PY" -m pip install -q torch torchvision; }
  fi
else
  echo "▶ PyTorch 已存在，略過"
fi

echo "▶ 安裝 gfpgan / realesrgan / 依賴 ..."
# 先裝 numpy<2 與 basicsr，避免 ABI/相容性問題
"$PY" -m pip install -q "numpy<2" opencv-python-headless
"$PY" -m pip install -q basicsr facexlib gfpgan realesrgan

echo "▶ 修正 basicsr 對新版 torchvision 的 import (functional_tensor 已移除) ..."
# 注意：不可 import basicsr（那個壞掉的 import 會在 patch 前先觸發），改用路徑掃描
"$PY" - <<'PY'
import glob, sys
sp = [p for p in sys.path if p.endswith("site-packages")]
sp = sp[0] if sp else glob.glob(sys.prefix + "/lib/*/site-packages")[0]
patched = 0
for fp in glob.glob(sp + "/basicsr/**/*.py", recursive=True):
    with open(fp, encoding="utf-8") as fh:
        s = fh.read()
    if "torchvision.transforms.functional_tensor" in s:
        with open(fp, "w", encoding="utf-8") as fh:
            fh.write(s.replace("torchvision.transforms.functional_tensor",
                               "torchvision.transforms.functional"))
        patched += 1
print(f"  已修正 {patched} 個檔案")
PY

echo
echo "✓ 人像模式環境完成: $VENV"
echo "  可用：.claude/skills/photo-4k/scripts/upscale-4k.sh --face photo.jpg out.png"
