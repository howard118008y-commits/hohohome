#!/usr/bin/env bash
#
# setup-upscayl.sh — 安裝 Upscayl 的命令列引擎與模型，供 photo-4k skill 使用。
#
# 下載:
#   1) upscayl-bin   ← github.com/upscayl/upscayl-ncnn releases (依平台)
#   2) 模型 .bin/.param ← github.com/upscayl/upscayl (resources/models)
# 安裝到:
#   ~/.cache/upscayl/{bin,models}
#
# 用法:
#   setup-upscayl.sh            # 安裝二進位 + 預設模型 (upscayl-standard-4x)
#   setup-upscayl.sh --all      # 同時下載全部模型
#   setup-upscayl.sh --models-only   # 只下載模型(已自備二進位)
#
set -euo pipefail

CACHE="$HOME/.cache/upscayl"
BIN_DIR="$CACHE/bin"
MODELS_DIR="$CACHE/models"
NCNN_REPO="upscayl/upscayl-ncnn"
MODELS_BASE="https://raw.githubusercontent.com/upscayl/upscayl/main/resources/models"

DEFAULT_MODELS=(upscayl-standard-4x)
ALL_MODELS=(upscayl-standard-4x ultrasharp-4x ultramix-balanced-4x \
            remacri-4x high-fidelity-4x digital-art-4x upscayl-lite-4x)

WANT_MODELS=("${DEFAULT_MODELS[@]}")
MODELS_ONLY=0

for a in "$@"; do
  case "$a" in
    --all)        WANT_MODELS=("${ALL_MODELS[@]}");;
    --models-only) MODELS_ONLY=1;;
    -h|--help)    sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; exit 0;;
    *) echo "未知選項: $a" >&2; exit 1;;
  esac
done

mkdir -p "$BIN_DIR" "$MODELS_DIR"

# ---- 下載工具：優先 curl，其次 wget，最後 python ----
dl() {  # dl <url> <out>
  local url="$1" out="$2"
  if command -v curl >/dev/null 2>&1; then curl -fsSL "$url" -o "$out"
  elif command -v wget >/dev/null 2>&1; then wget -qO "$out" "$url"
  else python3 -c 'import sys,urllib.request; urllib.request.urlretrieve(sys.argv[1],sys.argv[2])' "$url" "$out"
  fi
}

# ---- 平台關鍵字（對應 release 資產檔名）----
case "$(uname -s)" in
  Linux*)  PLAT="linux";;
  Darwin*) PLAT="macos";;
  MINGW*|MSYS*|CYGWIN*) PLAT="windows";;
  *) PLAT="linux";;
esac

# 用 git 協定列出 release tag，再組出資產下載網址。
# 某些網路環境會擋掉 github.com 的 HTML 頁面與 api.github.com（皆回 403），
# 但 git 協定與 /releases/download/ 直連仍可用，所以這是最穩的一條路。
discover_asset_via_git() {
  local tag
  tag="$(git ls-remote --tags --refs "https://github.com/$NCNN_REPO.git" 2>/dev/null \
        | sed 's#.*refs/tags/##' \
        | grep -E '^[0-9]{8}-[0-9]{6}$' | sort | tail -1)"
  [[ -n "$tag" ]] || return 1
  echo "https://github.com/$NCNN_REPO/releases/download/$tag/upscayl-bin-$tag-$PLAT.zip"
}

install_binary() {
  echo "▶ 取得 upscayl-bin (平台關鍵字: $PLAT) ..."
  local asset_url
  # 首選：git ls-remote 推導（不依賴 HTML 頁面或 API）
  asset_url="$(discover_asset_via_git || true)"
  if [[ -n "$asset_url" ]]; then
    echo "  由 git tag 推導出資產網址"
  fi

  # 備援：爬 releases 頁面（部分環境會 403）
  if [[ -z "$asset_url" ]]; then
  asset_url="$(python3 - "$PLAT" "$NCNN_REPO" <<'PY'
import re,sys,urllib.request
plat,repo=sys.argv[1],sys.argv[2]
UA={"User-Agent":"Mozilla/5.0"}
def get(u): return urllib.request.urlopen(urllib.request.Request(u,headers=UA),timeout=40)
try:
    tag=get(f"https://github.com/{repo}/releases/latest").geturl().rstrip("/").split("/")[-1]
    html=get(f"https://github.com/{repo}/releases/expanded_assets/{tag}").read().decode("utf-8","ignore")
    links=re.findall(rf'href="(/{repo}/releases/download/[^"]+)"',html)
    for l in sorted(set(links)):
        name=l.lower()
        if plat in name and name.endswith((".zip",".tar.gz",".tar.xz")):
            print("https://github.com"+l); break
except Exception as e:
    sys.stderr.write(f"查詢 release 頁面失敗: {e}\n")
PY
)"
  fi

  if [[ -z "$asset_url" ]]; then
    cat >&2 <<EOF
⚠ 無法自動找到 $PLAT 的 release 資產（網路政策可能擋住 github.com 頁面/API）。
  請手動到 https://github.com/$NCNN_REPO/releases 下載對應平台壓縮檔，
  解壓後把 upscayl-bin 放到: $BIN_DIR/
  或設定 UPSCAYL_BIN 環境變數指向你的 upscayl-bin。
EOF
    return 1
  fi
  echo "  下載: $asset_url"
  local tmp; tmp="$(mktemp -d)"
  local arc="$tmp/pkg"
  dl "$asset_url" "$arc"
  ( cd "$tmp" && case "$asset_url" in
      *.zip)    unzip -oq pkg;;
      *.tar.gz) tar xzf pkg;;
      *.tar.xz) tar xJf pkg;;
    esac )
  # 找出可執行檔與隨附的 vulkan 函式庫，一起搬過去
  local found
  found="$(find "$tmp" -type f \( -name 'upscayl-bin' -o -name 'upscayl-bin.exe' -o -name 'realesrgan-ncnn-vulkan' \) | head -1)"
  if [[ -z "$found" ]]; then echo "⚠ 壓縮檔內找不到二進位檔" >&2; return 1; fi
  cp -a "$(dirname "$found")"/. "$BIN_DIR"/ 2>/dev/null || cp "$found" "$BIN_DIR"/
  chmod +x "$BIN_DIR"/upscayl-bin 2>/dev/null || true
  rm -rf "$tmp"
  echo "✓ 二進位檔安裝到 $BIN_DIR/"
}

install_models() {
  echo "▶ 下載模型到 $MODELS_DIR ..."
  for m in "${WANT_MODELS[@]}"; do
    for ext in param bin; do
      if [[ -f "$MODELS_DIR/$m.$ext" ]]; then continue; fi
      echo "  - $m.$ext"
      dl "$MODELS_BASE/$m.$ext" "$MODELS_DIR/$m.$ext"
    done
  done
  echo "✓ 模型完成: ${WANT_MODELS[*]}"
}

[[ "$MODELS_ONLY" -eq 1 ]] || install_binary || true
install_models

echo
echo "完成。可驗證："
echo "  ls $BIN_DIR && ls $MODELS_DIR"
echo "接著就能用："
echo "  .claude/skills/photo-4k/scripts/upscale-4k.sh photo.jpg out.png"
