#!/usr/bin/env bash
# 一键打出 Dusk Ridge 的 Linux 版、Windows 版或 Android 调试 APK。
# 适用于 Linux 桌面与 WSL（WSLg）。
#
# 依赖全部收归在仓库的 DEPS/ 下（gitignore，不入库）：
#   DEPS/godot-<version>/Godot_v<version>-stable_linux.x86_64
#   DEPS/jdk-17/                 导出 Android 时自动准备
#   DEPS/android-sdk/            导出 Android 时自动准备
# 导出模板放在 Godot 用户目录的 export_templates/<version>.stable/。
# 缺什么自动下什么：Godot 与模板走 GitHub Releases，JDK 走 Adoptium，
# Android SDK 组件走 Google 官方仓库。编译过程不调用 Blender。
#
# 用法：
#   bash tools/build_linux.sh                         # Linux x86_64（默认）
#   bash tools/build_linux.sh 4.6.3 Windows           # Windows x64
#   bash tools/build_linux.sh 4.6.3 Android           # Android ARM64 调试 APK
#   bash tools/build_linux.sh 4.6.3 Linux builds/out
#   GODOT_PROXY=http://127.0.0.1:18889 bash tools/build_linux.sh
set -euo pipefail

GODOT_VERSION="${1:-4.6.3}"
PRESET="${2:-Linux}"
OUTPUT="${3:-}"

fail() {
  printf '[build] %s\n' "$*" >&2
  exit 1
}

[[ "$(uname -s)" == "Linux" ]] || fail "请在 Linux 或 WSL 上运行此脚本。"
[[ "$GODOT_VERSION" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || fail "Godot 版本号无效: $GODOT_VERSION"
case "$PRESET" in
  Linux|Windows|Android) ;;
  *) fail "未知预设: $PRESET（期望 Linux、Windows 或 Android）" ;;
esac
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_VERSION="$(sed -n 's/^config\/version="\([^"]*\)"[[:space:]]*$/\1/p' "$REPO_ROOT/project.godot")"
[[ -n "$PROJECT_VERSION" ]] || fail "project.godot 缺少 config/version。"
ARTIFACT_PREFIX="DuskRidge-$PROJECT_VERSION"
if [ -z "$OUTPUT" ]; then
  case "$PRESET" in
    Linux) OUTPUT="builds/Temp/$ARTIFACT_PREFIX-Linux-x86_64" ;;
    Windows) OUTPUT="builds/$ARTIFACT_PREFIX-Windows-x64.exe" ;;
    Android) OUTPUT="builds/$ARTIFACT_PREFIX-Android-arm64.apk" ;;
  esac
fi
if [[ "$OUTPUT" != /* ]]; then
  OUTPUT="$REPO_ROOT/$OUTPUT"
fi
OUTPUT_DIR="$(dirname "$OUTPUT")"
DEPS_DIR="$REPO_ROOT/DEPS"
GODOT_DIR="$DEPS_DIR/godot-$GODOT_VERSION"
GODOT_BIN="$GODOT_DIR/Godot_v${GODOT_VERSION}-stable_linux.x86_64"
BASE_URL="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable"
TPL_DIR="$HOME/.local/share/godot/export_templates/${GODOT_VERSION}.stable"
TPL_CACHE="$GODOT_DIR/templates.tpz"

JDK_DIR="$DEPS_DIR/jdk-17"
JDK_URL="https://github.com/adoptium/temurin17-binaries/releases/download/jdk-17.0.21.1%2B2/OpenJDK17U-jdk_x64_linux_hotspot_17.0.21.1_2.tar.gz"
JDK_SHA256="0b0ac5eab6db6abaec68c9913bcddb31321e5da411c45073d520d9c125e6f7b4"

ANDROID_SDK="$DEPS_DIR/android-sdk"
ANDROID_DOWNLOADS="$DEPS_DIR/android-downloads"
ANDROID_BUILD_TOOLS="36.1.0"
ANDROID_PLATFORM="36"
ANDROID_CMDLINE_TOOLS="commandlinetools-linux-17093898_latest.zip"
ANDROID_CMDLINE_TOOLS_SHA1="004febf4fc1c08a429c3a8bb9811ce5b48c69652"
ANDROID_PLATFORM_TOOLS="platform-tools_r37.0.4-linux.zip"
ANDROID_PLATFORM_TOOLS_SHA1="ea47cb02c83c6194957d618fe62c3d68bccd7f38"
ANDROID_BUILD_TOOLS_ZIP="build-tools_r36.1_linux.zip"
ANDROID_BUILD_TOOLS_SHA1="936a0d6bd5ae3e2118a7567dddbc95ff67ed46e9"
ANDROID_PLATFORM_ZIP="platform-36_r02.zip"
ANDROID_PLATFORM_SHA1="2c1a80dd4d9f7d0e6dd336ec603d9b5c55a6f576"

proxy_args=()
if [ -n "${GODOT_PROXY:-}" ]; then
  proxy_args=(-x "$GODOT_PROXY")
elif [ -n "${HTTPS_PROXY:-}" ]; then
  proxy_args=(-x "$HTTPS_PROXY")
elif [ -n "${HTTP_PROXY:-}" ]; then
  proxy_args=(-x "$HTTP_PROXY")
fi

download() { # $1=url $2=dest
  local url="$1" dest="$2" part="$2.part"
  mkdir -p "$(dirname "$dest")"
  echo "[deps] 下载 $url"
  # 先尝试续传；若服务端拒绝续传则从头下载。
  if ! curl --fail --show-error --location --retry 3 --retry-delay 2 \
      --connect-timeout 30 "${proxy_args[@]}" --continue-at - --output "$part" "$url"; then
    rm -f "$part"
    curl --fail --show-error --location --retry 3 --retry-delay 2 \
      --connect-timeout 30 "${proxy_args[@]}" --output "$part" "$url"
  fi
  mv -f "$part" "$dest"
}

verify_sum() { # $1=sha1|sha256 $2=expected $3=file
  local kind="$1" expected="$2" file="$3"
  local tool="sha1sum"
  [ "$kind" = "sha256" ] && tool="sha256sum"
  if ! printf '%s  %s\n' "$expected" "$file" | "$tool" -c --status -; then
    rm -f "$file"
    fail "校验失败: $file"
  fi
}

extract_zip() { # $1=zip $2=dest [$3=strip_prefix] [$4=rename_root:1]
  python3 - "$1" "$2" "${3:-}" "${4:-}" <<'PY'
import os
import shutil
import sys
import zipfile

zip_path, dest = sys.argv[1], sys.argv[2]
strip_prefix = sys.argv[3]
rename_root = sys.argv[4] == "1"
os.makedirs(dest, exist_ok=True)
with zipfile.ZipFile(zip_path) as archive:
    for info in archive.infolist():
        if info.is_dir():
            continue
        name = info.filename
        if strip_prefix:
            if not name.startswith(strip_prefix):
                continue
            name = name[len(strip_prefix):]
        elif rename_root:
            parts = name.split("/", 1)
            if len(parts) != 2 or not parts[1]:
                continue
            name = parts[1]
        if not name or name.startswith("/") or ".." in name.split("/"):
            continue
        out = os.path.join(dest, name)
        os.makedirs(os.path.dirname(out), exist_ok=True)
        with archive.open(info) as src, open(out, "wb") as dst:
            shutil.copyfileobj(src, dst)
        mode = (info.external_attr >> 16) & 0o777
        if mode:
            os.chmod(out, mode)
PY
}

ensure_godot() {
  if [ -x "$GODOT_BIN" ]; then
    echo "[deps] 编辑器已就绪: $GODOT_BIN"
    return
  fi
  mkdir -p "$GODOT_DIR"
  local zip="$GODOT_DIR/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip"
  if [ ! -s "$zip" ]; then
    download "$BASE_URL/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip" "$zip"
  fi
  echo "[deps] 解压编辑器..."
  extract_zip "$zip" "$GODOT_DIR"
  chmod +x "$GODOT_BIN"
  [ -x "$GODOT_BIN" ] || fail "解压后仍找不到 $GODOT_BIN"
}

ensure_templates() {
  local wanted=(
    version.txt
    linux_release.x86_64
    linux_debug.x86_64
    windows_release_x86_64.exe
    windows_debug_x86_64.exe
    windows_release_x86_64_console.exe
    windows_debug_x86_64_console.exe
    android_debug.apk
    android_release.apk
  )
  local missing=() name
  for name in "${wanted[@]}"; do
    [ -f "$TPL_DIR/$name" ] || missing+=("$name")
  done
  if [ "${#missing[@]}" -eq 0 ]; then
    echo "[deps] 导出模板已就绪: $TPL_DIR"
    return
  fi
  mkdir -p "$TPL_DIR"
  if [ ! -s "$TPL_CACHE" ]; then
    download "$BASE_URL/Godot_v${GODOT_VERSION}-stable_export_templates.tpz" "$TPL_CACHE"
  fi
  echo "[deps] 解压导出模板..."
  python3 - "$TPL_CACHE" "$TPL_DIR" "${missing[@]}" <<'PY'
import os
import shutil
import sys
import zipfile

archive_path, dest = sys.argv[1], sys.argv[2]
needed = set(sys.argv[3:])
with zipfile.ZipFile(archive_path) as archive:
    for info in archive.infolist():
        if info.is_dir():
            continue
        base = info.filename.removeprefix("templates/")
        if base not in needed:
            continue
        out = os.path.join(dest, base)
        os.makedirs(os.path.dirname(out), exist_ok=True)
        with archive.open(info) as src, open(out, "wb") as dst:
            shutil.copyfileobj(src, dst)
        mode = (info.external_attr >> 16) & 0o777
        os.chmod(out, mode if mode else (0o755 if base.endswith((".x86_64", ".exe")) else 0o644))
PY
  for name in "${wanted[@]}"; do
    [ -f "$TPL_DIR/$name" ] || fail "导出模板缺少 $name"
  done
  rm -f "$TPL_CACHE"
}

ensure_jdk() {
  if [ -x "$JDK_DIR/bin/java" ] && [ -x "$JDK_DIR/bin/javac" ] && [ -x "$JDK_DIR/bin/keytool" ]; then
    echo "[deps] JDK 17 已就绪: $JDK_DIR"
    return
  fi
  local archive="$ANDROID_DOWNLOADS/jdk17.tar.gz"
  if [ ! -s "$archive" ]; then
    download "$JDK_URL" "$archive"
  fi
  verify_sum sha256 "$JDK_SHA256" "$archive"
  echo "[deps] 解压 JDK 17..."
  rm -rf "$JDK_DIR"
  mkdir -p "$JDK_DIR"
  tar -xzf "$archive" --strip-components=1 -C "$JDK_DIR"
  [ -x "$JDK_DIR/bin/java" ] || fail "JDK 解压后缺少 bin/java"
}

ensure_android_sdk() {
  mkdir -p "$ANDROID_DOWNLOADS" "$ANDROID_SDK"

  local cmdline_zip="$ANDROID_DOWNLOADS/$ANDROID_CMDLINE_TOOLS"
  if [ ! -x "$ANDROID_SDK/cmdline-tools/latest/bin/sdkmanager" ]; then
    [ -s "$cmdline_zip" ] || download "https://dl.google.com/android/repository/$ANDROID_CMDLINE_TOOLS" "$cmdline_zip"
    verify_sum sha1 "$ANDROID_CMDLINE_TOOLS_SHA1" "$cmdline_zip"
    echo "[deps] 解压 Android Command-line Tools..."
    rm -rf "$ANDROID_SDK/cmdline-tools/latest"
    extract_zip "$cmdline_zip" "$ANDROID_SDK/cmdline-tools/latest" "cmdline-tools/"
    chmod +x "$ANDROID_SDK/cmdline-tools/latest/bin/"* 2>/dev/null || true
  fi

  local platform_tools_zip="$ANDROID_DOWNLOADS/$ANDROID_PLATFORM_TOOLS"
  if [ ! -x "$ANDROID_SDK/platform-tools/adb" ]; then
    [ -s "$platform_tools_zip" ] || download "https://dl.google.com/android/repository/$ANDROID_PLATFORM_TOOLS" "$platform_tools_zip"
    verify_sum sha1 "$ANDROID_PLATFORM_TOOLS_SHA1" "$platform_tools_zip"
    echo "[deps] 解压 Android Platform-Tools..."
    rm -rf "$ANDROID_SDK/platform-tools"
    extract_zip "$platform_tools_zip" "$ANDROID_SDK"
    chmod +x "$ANDROID_SDK/platform-tools/adb" "$ANDROID_SDK/platform-tools/fastboot" 2>/dev/null || true
  fi

  local build_tools_dir="$ANDROID_SDK/build-tools/$ANDROID_BUILD_TOOLS"
  local build_tools_zip="$ANDROID_DOWNLOADS/$ANDROID_BUILD_TOOLS_ZIP"
  if [ ! -x "$build_tools_dir/apksigner" ] || [ ! -x "$build_tools_dir/zipalign" ]; then
    [ -s "$build_tools_zip" ] || download "https://dl.google.com/android/repository/$ANDROID_BUILD_TOOLS_ZIP" "$build_tools_zip"
    verify_sum sha1 "$ANDROID_BUILD_TOOLS_SHA1" "$build_tools_zip"
    echo "[deps] 解压 Android Build-Tools $ANDROID_BUILD_TOOLS..."
    rm -rf "$build_tools_dir"
    extract_zip "$build_tools_zip" "$build_tools_dir" "" "1"
    find "$build_tools_dir" -maxdepth 1 -type f -exec chmod +x {} +
  fi

  local platform_dir="$ANDROID_SDK/platforms/android-$ANDROID_PLATFORM"
  local platform_zip="$ANDROID_DOWNLOADS/$ANDROID_PLATFORM_ZIP"
  if [ ! -f "$platform_dir/android.jar" ]; then
    [ -s "$platform_zip" ] || download "https://dl.google.com/android/repository/$ANDROID_PLATFORM_ZIP" "$platform_zip"
    verify_sum sha1 "$ANDROID_PLATFORM_SHA1" "$platform_zip"
    echo "[deps] 解压 Android Platform $ANDROID_PLATFORM..."
    rm -rf "$platform_dir"
    extract_zip "$platform_zip" "$platform_dir" "android-$ANDROID_PLATFORM/"
  fi
}

ensure_debug_keystore() {
  local keystore="$HOME/.local/share/godot/keystores/debug.keystore"
  if [ ! -f "$keystore" ]; then
    mkdir -p "$(dirname "$keystore")"
    echo "[deps] 生成 Android 调试密钥..."
    "$JDK_DIR/bin/keytool" -genkeypair -keystore "$keystore" \
      -storepass android -alias androiddebugkey -keypass android \
      -keyalg RSA -keysize 2048 -validity 10000 \
      -dname "cn=Godot, ou=Godot Engine, o=Stichting Godot, c=NL" >/dev/null 2>&1
  fi
  [ -f "$keystore" ] || fail "无法创建 Android 调试密钥: $keystore"
}

configure_android_editor() {
  local keystore="$HOME/.local/share/godot/keystores/debug.keystore"
  local settings="${XDG_CONFIG_HOME:-$HOME/.config}/godot/editor_settings-${GODOT_VERSION%.*}.tres"
  python3 - "$settings" "$JDK_DIR" "$ANDROID_SDK" "$keystore" <<'PY'
import os
import re
import sys

path, jdk, sdk, keystore = sys.argv[1:5]
os.makedirs(os.path.dirname(path), exist_ok=True)
if os.path.exists(path):
    text = open(path, encoding="utf-8").read()
else:
    text = '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
if "[resource]" not in text:
    text = text.rstrip("\n") + "\n\n[resource]\n"

def quote(value):
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'

values = {
    "export/android/java_sdk_path": jdk,
    "export/android/android_sdk_path": sdk,
    "export/android/debug_keystore": keystore,
    "export/android/debug_keystore_user": "androiddebugkey",
    "export/android/debug_keystore_pass": "android",
}
for key, value in values.items():
    line = f"{key} = {quote(value)}"
    pattern = re.compile(r"^" + re.escape(key) + r" = .*$", re.M)
    if pattern.search(text):
        text = pattern.sub(lambda _: line, text, count=1)
    else:
        text = text.rstrip("\n") + "\n" + line + "\n"
open(path, "w", encoding="utf-8").write(text)
PY
  echo "[deps] 已写入 Godot 编辑器 Android 路径: $settings"
}

run_godot() {
  local name="$1"
  shift
  local log="$DEPS_DIR/$name.log"
  echo "[build] $name"
  if ! "$GODOT_BIN" --headless --path "$REPO_ROOT" "$@" > "$log" 2>&1 ||
    grep -Eq '(^|[[:space:]])(SCRIPT ERROR|ERROR):' "$log"; then
    tail -80 "$log" >&2
    fail "$name 失败，完整日志: $log"
  fi
}

mkdir -p "$DEPS_DIR" "$OUTPUT_DIR"
touch "$DEPS_DIR/.gdignore" "$OUTPUT_DIR/.gdignore"

ensure_godot
ensure_templates

ver="$("$GODOT_BIN" --version)"
echo "[build] Godot 版本: $ver"
case "$ver" in
  "$GODOT_VERSION"*) ;;
  *) fail "版本不符: 期望 $GODOT_VERSION，实际 $ver" ;;
esac

if [ "$PRESET" = "Android" ]; then
  ensure_jdk
  ensure_android_sdk
  ensure_debug_keystore
  export JAVA_HOME="$JDK_DIR"
  export ANDROID_HOME="$ANDROID_SDK"
  export PATH="$JDK_DIR/bin:$ANDROID_SDK/platform-tools:$PATH"
fi

run_godot import --editor --import

if [ "$PRESET" = "Android" ]; then
  configure_android_editor
fi

if [ "$PRESET" = "Android" ]; then
  run_godot "export-$PRESET" --export-debug "$PRESET" "$OUTPUT"
else
  run_godot "export-$PRESET" --export-release "$PRESET" "$OUTPUT"
fi

[ -s "$OUTPUT" ] || fail "未生成产物: $OUTPUT"
if [ "$PRESET" = "Windows" ]; then
  python3 - "$OUTPUT" "$REPO_ROOT/builds" <<'PY'
import os
import sys
import tempfile
import zipfile
from pathlib import Path

exe = Path(sys.argv[1])
dll = exe.with_name("libgdsqlite.windows.template_release.x86_64.dll")
if not dll.is_file():
    raise SystemExit(f"Windows 发布包缺少 SQLite DLL: {dll}")
dest = Path(sys.argv[2])
dest.mkdir(parents=True, exist_ok=True)
package = dest / (exe.stem + ".zip")
staging_dir = dest / "Temp"
staging_dir.mkdir(parents=True, exist_ok=True)
with tempfile.NamedTemporaryFile(dir=staging_dir, suffix=".zip", delete=False) as temp:
    staged = Path(temp.name)
try:
    with zipfile.ZipFile(staged, "w", zipfile.ZIP_DEFLATED) as archive:
        for item in (exe, dll):
            archive.write(item, item.name)
    os.replace(staged, package)
finally:
    staged.unlink(missing_ok=True)
print(f"[build] Windows 发布包（含 EXE 和 SQLite DLL）: {package}")
PY
fi
ls -lh "$OUTPUT"
echo "[build] 成功: $OUTPUT"
