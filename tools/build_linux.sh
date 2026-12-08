#!/usr/bin/env bash
# 一键打出 Dusk Ridge 的 Linux 版（工程化编译入口）。
#
# 依赖全部收归在仓库的 DEPS/ 下（gitignore，不入库）：
#   DEPS/godot-<version>/Godot_v<version>-stable_linux.x86_64
# 缺什么自动下什么：编辑器走 GitHub Releases，导出模板走同一来源的 .tpz。
# 编译过程不调用 Blender（见 README 的构建说明）。
#
# 用法：
#   bash tools/build_linux.sh
#   GODOT_PROXY=http://127.0.0.1:18889 bash tools/build_linux.sh
set -euo pipefail

GODOT_VERSION="${1:-4.6.3}"
PRESET="${2:-Linux}"
OUTPUT="${3:-builds/DuskRidge-Linux.x86_64}"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_DIR="$REPO_ROOT/DEPS/godot-$GODOT_VERSION"
GODOT_BIN="$GODOT_DIR/Godot_v${GODOT_VERSION}-stable_linux.x86_64"
BASE_URL="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable"
TPL_DIR="$HOME/.local/share/godot/export_templates/${GODOT_VERSION}.stable"

proxy_args=()
if [ -n "${GODOT_PROXY:-}" ]; then
  proxy_args=(-x "$GODOT_PROXY")
elif [ -n "${HTTPS_PROXY:-}" ]; then
  proxy_args=(-x "$HTTPS_PROXY")
elif [ -n "${HTTP_PROXY:-}" ]; then
  proxy_args=(-x "$HTTP_PROXY")
fi

download() { # $1=url $2=dest
  echo "[deps] 下载 $1"
  curl -L --retry 3 "${proxy_args[@]}" -o "$2" "$1"
}

ensure_godot() {
  if [ -x "$GODOT_BIN" ]; then
    echo "[deps] 编辑器已就绪: $GODOT_BIN"
    return
  fi
  mkdir -p "$GODOT_DIR"
  zip="$GODOT_DIR/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip"
  download "$BASE_URL/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip" "$zip"
  echo "[deps] 解压编辑器..."
  unzip -o "$zip" -d "$GODOT_DIR"
  chmod +x "$GODOT_BIN"
  [ -x "$GODOT_BIN" ] || { echo "解压后仍找不到 $GODOT_BIN" >&2; exit 1; }
}

ensure_templates() {
  if [ -f "$TPL_DIR/linux_release.x86_64" ]; then
    echo "[deps] 导出模板已就绪: $TPL_DIR"
    return
  fi
  mkdir -p "$TPL_DIR"
  tpz="$TPL_DIR/templates.tpz" # 本质是 zip，约 1GB，只在缺模板时下一次
  download "$BASE_URL/Godot_v${GODOT_VERSION}-stable_export_templates.tpz" "$tpz"
  echo "[deps] 解压导出模板..."
  unzip -o "$tpz" -d "$TPL_DIR"
  rm -f "$tpz"
  [ -f "$TPL_DIR/linux_release.x86_64" ] || { echo "模板解压后仍缺 linux_release.x86_64" >&2; exit 1; }
}

ensure_godot
ensure_templates

ver="$("$GODOT_BIN" --version)"
echo "[build] Godot 版本: $ver"
case "$ver" in
  "$GODOT_VERSION"*) ;;
  *) echo "版本不符: 期望 $GODOT_VERSION，实际 $ver" >&2; exit 1 ;;
esac

out="$REPO_ROOT/$OUTPUT"
echo "[build] 导出预设 $PRESET -> $out"
"$GODOT_BIN" --headless --path "$REPO_ROOT" --export-release "$PRESET" "$out"
ls -lh "$out"
echo "[build] 成功"
