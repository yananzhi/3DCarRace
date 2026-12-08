#!/usr/bin/env bash
# 导出 Dusk Ridge 的 macOS 通用版。参数顺序与 build_linux.sh 相同。
#   bash tools/build_macos.sh
#   bash tools/build_macos.sh 4.6.3 macOS "builds/Dusk Ridge.dmg"
set -euo pipefail

fail() {
  printf '[build] %s\n' "$*" >&2
  exit 1
}

GODOT_VERSION="${1:-4.6.3}"
PRESET="${2:-macOS}"
[[ "$(uname -s)" == Darwin ]] || fail "请在 macOS 上运行此脚本。"
[[ "$PRESET" == macOS ]] || fail "请使用 macOS 预设。"
[[ "$GODOT_VERSION" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || fail "Godot 版本号无效。"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_VERSION="$(sed -n 's/^config\/version="\([^"]*\)"$/\1/p' "$REPO_ROOT/project.godot")"
[[ -n "$PROJECT_VERSION" ]] || fail "project.godot 缺少 config/version。"
OUT="${3:-builds/Dusk Ridge $PROJECT_VERSION.app}"
if [[ "$OUT" != /* ]]; then
  OUT="$REPO_ROOT/$OUT"
fi
case "$OUT" in
  *.app|*.dmg) ;;
  *) fail "产物路径必须以 .app 或 .dmg 结尾。" ;;
esac

DEPS_DIR="$REPO_ROOT/DEPS"
GODOT_DIR="$DEPS_DIR/godot-$GODOT_VERSION"
GODOT_APP="$GODOT_DIR/Godot.app"
GODOT_BIN="$GODOT_APP/Contents/MacOS/Godot"
BASE_URL="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable"
TEMPLATE_DIR="$HOME/Library/Application Support/Godot/export_templates/${GODOT_VERSION}.stable"

mkdir -p "$GODOT_DIR" "$(dirname "$OUT")"
touch "$DEPS_DIR/.gdignore"
WORK_DIR="$(mktemp -d "$(dirname "$OUT")/.dusk-macos.XXXXXX")"
PREVIOUS_OUTPUT="$WORK_DIR/previous"

cleanup() {
  if [[ -e "$PREVIOUS_OUTPUT" && ! -e "$OUT" ]]; then
    mv "$PREVIOUS_OUTPUT" "$OUT" || return
  fi
  find "$WORK_DIR" -depth -delete
}
trap cleanup EXIT

download() {
  local proxy="${GODOT_PROXY:-${HTTPS_PROXY:-${HTTP_PROXY:-}}}"
  local args=(--fail --show-error --location --retry 3)
  if [[ -n "$proxy" ]]; then
    args+=(-x "$proxy")
  fi
  printf '[deps] 下载 %s\n' "$1"
  curl "${args[@]}" -o "$2" "$1"
}

if [[ ! -x "$GODOT_BIN" ]]; then
  [[ ! -e "$GODOT_APP" ]] || fail "Godot 编辑器缓存不完整，请移走 $GODOT_APP 后重试。"
  editor_archive="Godot_v${GODOT_VERSION}-stable_macos.universal.zip"
  download "$BASE_URL/$editor_archive" "$WORK_DIR/editor.zip"
  ditto -x -k "$WORK_DIR/editor.zip" "$WORK_DIR/editor"
  [[ -x "$WORK_DIR/editor/Godot.app/Contents/MacOS/Godot" ]] || fail "编辑器压缩包缺少 Godot。"
  mv "$WORK_DIR/editor/Godot.app" "$GODOT_APP"
fi

version="$("$GODOT_BIN" --version)"
[[ "$version" == "$GODOT_VERSION.stable."* ]] || fail "Godot 版本不符，期望 $GODOT_VERSION stable，实际 $version。"
printf '[build] Godot %s\n' "$version"

if [[ ! -s "$TEMPLATE_DIR/macos.zip" ]]; then
  download "$BASE_URL/Godot_v${GODOT_VERSION}-stable_export_templates.tpz" "$WORK_DIR/templates.tpz"
  unzip -p "$WORK_DIR/templates.tpz" templates/macos.zip > "$WORK_DIR/macos.zip"
  [[ -s "$WORK_DIR/macos.zip" ]] || fail "导出模板缺少 macos.zip。"
  mkdir -p "$TEMPLATE_DIR"
  mv "$WORK_DIR/macos.zip" "$TEMPLATE_DIR/macos.zip"
fi

run_godot() {
  local step="$1"
  shift
  local log="$WORK_DIR/$step.log"
  if ! "$GODOT_BIN" --headless --path "$REPO_ROOT" "$@" > "$log" 2>&1 ||
    grep -Eq '(^|[[:space:]])(SCRIPT ERROR|ERROR):' "$log"; then
    cat "$log" >&2
    fail "$step 失败。"
  fi
}

artifact="$WORK_DIR/$(basename "$OUT")"
printf '[build] 导入项目资源\n'
run_godot import --editor --import
printf '[build] 导出 %s 到 %s\n' "$PRESET" "$OUT"
run_godot export --export-release "$PRESET" "$artifact"
case "$OUT" in
  *.app) [[ -f "$artifact/Contents/Info.plist" ]] || fail "缺少导出的 App。" ;;
  *.dmg) [[ -s "$artifact" ]] || fail "缺少导出的 DMG。" ;;
esac
if [[ -e "$OUT" ]]; then
  mv "$OUT" "$PREVIOUS_OUTPUT"
fi
mv "$artifact" "$OUT"
printf '[build] 已生成 %s\n' "$OUT"
