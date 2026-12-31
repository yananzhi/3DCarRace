#!/usr/bin/env bash
# 同时生成 Dusk Ridge 的 macOS 通用版 .app 和 .dmg。
# 第三个参数可用 .app 或 .dmg 指定两个产物的目录和文件名。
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
PROJECT_VERSION="$(sed -n 's/^config\/version="\([^"]*\)"[[:space:]]*$/\1/p' "$REPO_ROOT/project.godot")"
[[ -n "$PROJECT_VERSION" ]] || fail "project.godot 缺少 config/version。"
OUT="${3:-builds/DuskRidge-$PROJECT_VERSION-macOS-universal.app}"
if [[ "$OUT" != /* ]]; then
  OUT="$REPO_ROOT/$OUT"
fi
case "$OUT" in
  *.app|*.dmg) ;;
  *) fail "产物路径必须以 .app 或 .dmg 结尾。" ;;
esac
OUT_STEM="${OUT%.*}"
OUT_NAME="$(basename "$OUT_STEM")"

DEPS_DIR="$REPO_ROOT/DEPS"
GODOT_DIR="$DEPS_DIR/godot-$GODOT_VERSION"
GODOT_APP="$GODOT_DIR/Godot.app"
GODOT_BIN="$GODOT_APP/Contents/MacOS/Godot"
BASE_URL="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable"
TEMPLATE_DIR="$HOME/Library/Application Support/Godot/export_templates/${GODOT_VERSION}.stable"

mkdir -p "$GODOT_DIR" "$(dirname "$OUT")"
touch "$DEPS_DIR/.gdignore"
LOCK_DIR="$DEPS_DIR/.macos-build.lock"
mkdir "$LOCK_DIR" 2>/dev/null || fail "无法取得 macOS 构建锁：$LOCK_DIR"
WORK_DIR=
PUBLISHING=false

restore_outputs() {
  local extension output staged previous
  for extension in app dmg; do
    output="$OUT_STEM.$extension"
    staged="$STAGE_DIR/$OUT_NAME.$extension"
    previous="$WORK_DIR/previous.$extension"
    if [[ ! -e "$staged" && ( -e "$output" || -L "$output" ) ]]; then
      mv "$output" "$staged" || return 1
    fi
    if [[ -e "$previous" || -L "$previous" ]]; then
      mv "$previous" "$output" || return 1
    fi
  done
}

cleanup() {
  if [[ "$PUBLISHING" == true ]] && ! restore_outputs; then
    printf '[build] 恢复产物失败，备份保留在 %s\n' "$WORK_DIR" >&2
    rmdir "$LOCK_DIR"
    return 1
  fi
  rmdir "$LOCK_DIR"
  if [[ -n "$WORK_DIR" ]]; then
    find "$WORK_DIR" -depth -delete
  fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
WORK_DIR="$(mktemp -d "$(dirname "$OUT")/.dusk-macos.XXXXXX")"
STAGE_DIR="$WORK_DIR/staged"
mkdir "$STAGE_DIR"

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

app="$STAGE_DIR/$OUT_NAME.app"
dmg="$WORK_DIR/$OUT_NAME.dmg"
printf '[build] 导入项目资源\n'
run_godot import --editor --import
printf '[build] 导出 %s 应用\n' "$PRESET"
run_godot export --export-release "$PRESET" "$app"
[[ -f "$app/Contents/Info.plist" ]] || fail "缺少导出的 App。"

printf '[build] 从同一份 App 打包 DMG\n'
hdiutil create -quiet -volname "$OUT_NAME" -fs HFS+ -format UDZO -srcfolder "$STAGE_DIR" "$dmg"
[[ -s "$dmg" ]] || fail "缺少打包后的 DMG。"
mv "$dmg" "$STAGE_DIR/$OUT_NAME.dmg"

# 两份产物都就绪后才替换旧版本。中途失败时由 cleanup 恢复。
PUBLISHING=true
for extension in app dmg; do
  output="$OUT_STEM.$extension"
  if [[ -e "$output" || -L "$output" ]]; then
    mv "$output" "$WORK_DIR/previous.$extension"
  fi
done
for extension in app dmg; do
  mv "$STAGE_DIR/$OUT_NAME.$extension" "$OUT_STEM.$extension"
done
PUBLISHING=false
printf '[build] 已生成 %s.app\n[build] 已生成 %s.dmg\n' "$OUT_STEM" "$OUT_STEM"
