#!/usr/bin/env bash
#
# setup-waifu2x.sh — 安裝「動漫模式」需要的 Python 環境 (waifu2x / nunif)。
#
# 與人像模式共用同一個 venv（都需要 PyTorch），避免重複下載約 2GB。
# 若人像模式已安裝過，這裡只會補上缺少的少數套件。
#
# 用法:
#   setup-waifu2x.sh          # CPU 版 PyTorch（可攜、較慢）
#   setup-waifu2x.sh --gpu    # CUDA 版 PyTorch（需 NVIDIA GPU）
#
set -euo pipefail
source "$(cd "$(dirname "$0")" && pwd)/_venv.sh"

VENV="$(upscayl_venv_path)"
GPU=0
for a in "$@"; do
  case "$a" in
    --gpu) GPU=1;;
    -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0;;
  esac
done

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
    # 優先用 PyTorch CPU 索引；若該站被網路政策封鎖(403)，退回 PyPI 的 wheel
    "$PY" -m pip install -q torch torchvision --index-url https://download.pytorch.org/whl/cpu \
      || { echo "  ⚠ CPU 索引不可用，改用 PyPI wheel"; "$PY" -m pip install -q torch torchvision; }
  fi
else
  echo "▶ PyTorch 已存在，略過"
fi

echo "▶ 安裝 waifu2x (nunif) 依賴 ..."
# nunif 要求 numpy < 2
"$PY" -m pip install -q "numpy<2" pillow packaging tqdm requests scipy \
  psutil pyyaml platformdirs diskcache filelock

# 本地 clone nunif：torch.hub 從 GitHub 載入時會呼叫 api.github.com 驗證是否為
# fork，該 API 未授權時常回 403。改成本地載入(source='local')可完全繞開。
NUNIF="${UPSCAYL_NUNIF:-${XDG_CACHE_HOME:-$HOME/.cache}/upscayl/nunif}"
if [[ -f "$NUNIF/hubconf.py" ]]; then
  echo "▶ 更新本地 nunif: $NUNIF"
  git -C "$NUNIF" pull --ff-only --depth 1 origin master >/dev/null 2>&1 || echo "  (略過更新)"
else
  echo "▶ 下載 nunif 原始碼到: $NUNIF"
  rm -rf "$NUNIF"
  git clone --depth 1 https://github.com/nagadomi/nunif.git "$NUNIF"
fi

echo "▶ 預先下載模型（約 438MB，首次較久）..."
"$PY" - "$NUNIF" <<'PY'
import sys, torch
torch.hub.load(sys.argv[1], "waifu2x", source="local",
               model_type="art", method="scale4x", noise_level=1,
               trust_repo=True)
print("  ✓ 模型已快取")
PY

echo
echo "✓ 動漫模式環境完成: $VENV"
echo "  可用：.claude/skills/photo-4k/scripts/upscale-4k.sh --anime art.png out.png"
