#!/usr/bin/env bash
#
# upscale-4k.sh — 用 Upscayl (Real-ESRGAN ncnn) 把照片放大到 4K。
# 屬於 "photo-4k" Claude Code skill。
#
# 用法:
#   upscale-4k.sh [選項] <輸入檔或資料夾> <輸出檔或資料夾>
#
# 範例:
#   upscale-4k.sh photo.jpg out.png                 # 放大到 4K 寬 (3840px)
#   upscale-4k.sh -n ultrasharp-4x photo.jpg out.png
#   upscale-4k.sh -s 4 --no-4k photo.jpg out.png    # 固定 4 倍
#   upscale-4k.sh ./photos ./photos_4k              # 批次
#   upscale-4k.sh --face portrait.jpg out.png       # 人像模式(GFPGAN 修臉)
#   upscale-4k.sh --anime art.png out.png           # 動漫模式(waifu2x)
#
set -euo pipefail

MODEL="upscayl-standard-4x"
SCALE="4"
WIDTH="3840"      # 4K UHD 寬度；--no-4k 會清掉
FORMAT="png"
TILE=""
GPU=""
TTA=""
FACE=""
ANIME=""

err() { echo "錯誤: $*" >&2; exit 1; }

# ---- 解析參數 ----
POSITIONAL=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -n|--model)  MODEL="$2"; shift 2;;
    -s|--scale)  SCALE="$2"; shift 2;;
    -w|--width)  WIDTH="$2"; shift 2;;
    --no-4k)     WIDTH=""; shift;;
    -f|--format) FORMAT="$2"; shift 2;;
    -t|--tile)   TILE="$2"; shift 2;;
    -g|--gpu)    GPU="$2"; shift 2;;
    -x|--tta)    TTA="1"; shift;;
    --face)      FACE="1"; shift;;
    --anime)     ANIME="1"; shift;;
    -h|--help)
      sed -n '3,15p' "$0" | sed 's/^# \{0,1\}//'; exit 0;;
    -*) err "未知選項: $1";;
    *)  POSITIONAL+=("$1"); shift;;
  esac
done

[[ ${#POSITIONAL[@]} -eq 2 ]] || err "需要 2 個參數：<輸入> <輸出>（用 -h 看說明）"
INPUT="${POSITIONAL[0]}"
OUTPUT="${POSITIONAL[1]}"
[[ -e "$INPUT" ]] || err "找不到輸入: $INPUT"

[[ -n "$FACE" && -n "$ANIME" ]] && err "--face 與 --anime 不能同時使用"

# 人像模式：委派給 GFPGAN 後端 (face-upscale.sh)
if [[ -n "$FACE" ]]; then
  SUB_ARGS=(-s "$SCALE")
  if [[ -n "$WIDTH" ]]; then SUB_ARGS+=(-w "$WIDTH"); else SUB_ARGS+=(--no-4k); fi
  exec "$(dirname "$0")/face-upscale.sh" "${SUB_ARGS[@]}" "$INPUT" "$OUTPUT"
fi

# 動漫模式：委派給 waifu2x 後端 (anime-upscale.sh)
if [[ -n "$ANIME" ]]; then
  SUB_ARGS=(-s "$SCALE")
  if [[ -n "$WIDTH" ]]; then SUB_ARGS+=(-w "$WIDTH"); else SUB_ARGS+=(--no-4k); fi
  exec "$(dirname "$0")/anime-upscale.sh" "${SUB_ARGS[@]}" "$INPUT" "$OUTPUT"
fi

# ---- 找二進位檔 ----
BIN="${UPSCAYL_BIN:-}"
if [[ -z "$BIN" ]]; then
  for cand in upscayl-bin realesrgan-ncnn-vulkan; do
    if command -v "$cand" >/dev/null 2>&1; then BIN="$(command -v "$cand")"; break; fi
  done
fi
[[ -z "$BIN" && -x "$HOME/.cache/upscayl/bin/upscayl-bin" ]] && BIN="$HOME/.cache/upscayl/bin/upscayl-bin"
[[ -n "$BIN" ]] || err "找不到 upscayl-bin。請先執行 setup-upscayl.sh，或設定 UPSCAYL_BIN 環境變數。"

# ---- 找模型資料夾 ----
MODELS="${UPSCAYL_MODELS:-}"
if [[ -z "$MODELS" ]]; then
  for cand in "$HOME/.cache/upscayl/models" "$(dirname "$BIN")/../models" "$(dirname "$BIN")/models" "./models"; do
    if [[ -f "$cand/$MODEL.param" ]]; then MODELS="$cand"; break; fi
  done
fi
[[ -n "$MODELS" && -f "$MODELS/$MODEL.param" ]] || \
  err "找不到模型 '$MODEL'。請先執行 setup-upscayl.sh，或設定 UPSCAYL_MODELS 指向模型資料夾。"

# ---- 組 CLI 參數 ----
ARGS=(-i "$INPUT" -o "$OUTPUT" -m "$MODELS" -n "$MODEL" -f "$FORMAT")
if [[ -n "$WIDTH" ]]; then
  ARGS+=(-w "$WIDTH")          # 鎖定到 4K 寬
else
  ARGS+=(-s "$SCALE")          # 改用倍率
fi
[[ -n "$TILE" ]] && ARGS+=(-t "$TILE")
[[ -n "$GPU"  ]] && ARGS+=(-g "$GPU")
[[ -n "$TTA"  ]] && ARGS+=(-x)

if [[ -n "$WIDTH" ]]; then SIZE_DESC="寬度=${WIDTH}px (4K)"; else SIZE_DESC="倍率=${SCALE}x"; fi
echo "▶ 放大中: $INPUT → $OUTPUT"
echo "  模型=$MODEL  $SIZE_DESC  格式=$FORMAT"
echo "  binary=$BIN"
echo "  → $BIN ${ARGS[*]}"

"$BIN" "${ARGS[@]}"
echo "✓ 完成: $OUTPUT"
