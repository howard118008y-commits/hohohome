#!/usr/bin/env bash
#
# _venv.sh — 共用函式：解析 photo-4k 的 Python venv 路徑。
#
# 人像模式(GFPGAN) 與 動漫模式(waifu2x) 都需要 PyTorch，共用同一個 venv
# 以避免重複下載約 2GB 的 torch。
#
# 使用: source "$(dirname "$0")/_venv.sh"; VENV="$(upscayl_venv_path)"
#
# 解析順序:
#   1) $UPSCAYL_VENV 環境變數（使用者自訂）
#   2) ~/.cache/upscayl/py-venv     （目前的共用位置）
#   3) ~/.cache/upscayl/gfpgan-venv （舊版位置，向下相容）
#   都不存在時回傳 (2) 作為預設安裝位置。

upscayl_venv_path() {
  local base="${XDG_CACHE_HOME:-$HOME/.cache}/upscayl"
  if [[ -n "${UPSCAYL_VENV:-}" ]]; then
    echo "$UPSCAYL_VENV"; return 0
  fi
  local c
  for c in "$base/py-venv" "$base/gfpgan-venv"; do
    if [[ -x "$c/bin/python" ]]; then echo "$c"; return 0; fi
  done
  echo "$base/py-venv"
}
