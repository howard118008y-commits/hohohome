#!/usr/bin/env bash
#
# anime-upscale.sh — 動漫模式：waifu2x (nunif) 放大插畫/動漫圖到 4K。
# 由 upscale-4k.sh --anime 呼叫，也可直接使用。
#
# 用法:
#   anime-upscale.sh [選項] <輸入檔或資料夾> <輸出檔或資料夾>
# 選項:
#   -s, --scale <1|2|4>   放大倍率 (預設 4)
#   -w, --width <px>      目標寬度 (預設 3840=4K)
#   --no-4k               不鎖定 4K 寬
#   -n, --noise <-1..3>   降噪等級，-1=不降噪 (預設 1)
#   --style <art|art_scan|photo>  模型風格 (預設 art)
#   --tile <n>            tile 大小 (預設 256)
#   --tta                 TTA 模式(更慢、品質略好)
#
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
source "$HERE/_venv.sh"

PY="$(upscayl_venv_path)/bin/python"

SCALE=4; WIDTH=3840; NOISE=1; STYLE=art; TILE=256; TTA=()
POS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -s|--scale)  SCALE="$2"; shift 2;;
    -w|--width)  WIDTH="$2"; shift 2;;
    --no-4k)     WIDTH=0; shift;;
    -n|--noise)  NOISE="$2"; shift 2;;
    --style)     STYLE="$2"; shift 2;;
    --tile)      TILE="$2"; shift 2;;
    --tta)       TTA=(--tta); shift;;
    -h|--help)   sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; exit 0;;
    -*) echo "未知選項: $1" >&2; exit 1;;
    *)  POS+=("$1"); shift;;
  esac
done

[[ ${#POS[@]} -eq 2 ]] || { echo "需要 2 個參數：<輸入> <輸出>" >&2; exit 1; }
[[ -x "$PY" ]] || { echo "找不到動漫模式環境。請先執行： .claude/skills/photo-4k/scripts/setup-waifu2x.sh" >&2; exit 1; }

exec "$PY" "$HERE/waifu2x_infer.py" \
  -i "${POS[0]}" -o "${POS[1]}" -s "$SCALE" -w "$WIDTH" \
  -n "$NOISE" --style "$STYLE" --tile "$TILE" "${TTA[@]}"
