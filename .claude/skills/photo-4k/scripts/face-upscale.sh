#!/usr/bin/env bash
#
# face-upscale.sh — 人像模式：GFPGAN 修臉 + Real-ESRGAN 背景放大到 4K。
# 由 upscale-4k.sh --face 呼叫，也可直接使用。
#
# 用法:
#   face-upscale.sh [選項] <輸入檔或資料夾> <輸出檔或資料夾>
# 選項:
#   -s, --scale <n>    放大倍率 (預設 4)
#   -w, --width <px>   目標寬度 (預設 3840=4K)；--no-4k 清除
#   --no-4k            不鎖定 4K 寬
#   -v, --version <1.4|1.3>   GFPGAN 模型版本 (預設 1.4)
#   --weight <0-1>     臉部保真權重 (預設 0.5)
#
set -euo pipefail

VENV="$HOME/.cache/upscayl/gfpgan-venv"
PY="$VENV/bin/python"
HERE="$(cd "$(dirname "$0")" && pwd)"

SCALE=4; WIDTH=3840; VER=1.4; WEIGHT=0.5
POS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -s|--scale)   SCALE="$2"; shift 2;;
    -w|--width)   WIDTH="$2"; shift 2;;
    --no-4k)      WIDTH=0; shift;;
    -v|--version) VER="$2"; shift 2;;
    --weight)     WEIGHT="$2"; shift 2;;
    -h|--help)    sed -n '2,17p' "$0"|sed 's/^# \{0,1\}//'; exit 0;;
    -*) echo "未知選項: $1" >&2; exit 1;;
    *)  POS+=("$1"); shift;;
  esac
done

[[ ${#POS[@]} -eq 2 ]] || { echo "需要 2 個參數：<輸入> <輸出>" >&2; exit 1; }
[[ -x "$PY" ]] || { echo "找不到人像模式環境。請先執行： .claude/skills/photo-4k/scripts/setup-gfpgan.sh" >&2; exit 1; }

exec "$PY" "$HERE/gfpgan_infer.py" \
  -i "${POS[0]}" -o "${POS[1]}" -s "$SCALE" -w "$WIDTH" -v "$VER" --weight "$WEIGHT"
