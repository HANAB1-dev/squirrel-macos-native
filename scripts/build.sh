#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"
OUT="${OUT_DIR:-$ROOT/dist}"
BASE="${SQUIRREL_BASE:-/Library/Input Methods/Squirrel.app}"
FETCH=0
WITH_PREVIEW=0
SKIP_TEST=0
SAVE_TESTS_DIR=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --fetch) FETCH=1; shift ;;
    --with-preview) WITH_PREVIEW=1; shift ;;
    --skip-test) SKIP_TEST=1; shift ;;
    --save-tests)
      SAVE_TESTS_DIR="${2:-}"
      test -n "$SAVE_TESTS_DIR" || { echo "--save-tests 需要指定目录参数" >&2; exit 2; }
      shift 2
      ;;
    -h|--help)
      cat <<'EOF'
Usage: bash scripts/build.sh [--fetch] [--with-preview] [--skip-test] [--save-tests <dir>]

Options:
  --fetch             拉取固定版本源码，必要时下载并验证官方基础包（不安装）
  --with-preview      将独立的 CapsulePreview 预览器压缩包一并输出到 OUT_DIR
  --skip-test         跳过 CapsulePreview 自动化渲染与多配置测试
  --save-tests <dir>  将测试截图复制到指定目录（不删除已有不相关目录）

Environment variables:
  SQUIRREL_BASE       官方鼠须管 1.1.2 .app 路径（默认 /Library/Input Methods/Squirrel.app）
  SQUIRREL_SRC        官方 1.1.2 Git 工作树（含锁定的 librime 与 Sparkle 子模块）
  SOURCES_DIR         离线源码包目录（含 Squirrel-1.1.2.tar.gz, librime.tar.gz, Sparkle.tar.gz）
  OUT_DIR             成品输出目录（默认 ./dist，仅写出指定压缩包与 sha256，不会清空已有目录）
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
  esac
done

test "$(uname -m)" = arm64 || { echo "请在 Apple Silicon (arm64) 原生终端下运行" >&2; exit 1; }
source "$ROOT/scripts/upstream.sh"
(cd "$ROOT/licenses" && shasum -a 256 -c SHA256SUMS >/dev/null)
WORK="$(mktemp -d "${TMPDIR:-/tmp}/squirrel-native-build.XXXXXXXX")"
trap 'rm -rf "$WORK"' EXIT

SRC="$WORK/source"
mkdir -p "$SRC" "$OUT"
OUT="$(cd "$OUT" && pwd)"

prepare_sources
prepare_base

echo "==> [v$VERSION] 现场生成矢量图标 (MenuIcon.m & Plain.m)..."
clang -fobjc-arc -framework Foundation -framework CoreGraphics "$ROOT/icons/MenuIcon.m" -o "$WORK/gen_menu_icon"
clang -fobjc-arc -framework Foundation -framework CoreGraphics "$ROOT/icons/Plain.m" -o "$WORK/gen_plain_icon"
"$WORK/gen_menu_icon" "$WORK/rime.pdf"
"$WORK/gen_plain_icon" "$WORK/plain.pdf"
/usr/bin/perl "$ROOT/scripts/stable-icons.pl" "$WORK/rime.pdf" "$WORK/plain.pdf"
cp "$WORK/rime.pdf" "$SRC/resources/rime.pdf"

echo "==> 应用补丁 NativeCapsule.patch..."
(cd "$SRC" && git apply --no-index --check "$ROOT/patches/NativeCapsule.patch" && git apply --no-index "$ROOT/patches/NativeCapsule.patch")

OUT_BUILD="$WORK/build"
mkdir -p "$OUT_BUILD"
OUT_SAVED="$OUT"
OUT="$OUT_BUILD"
source "$ROOT/scripts/compiler.sh"
OUT="$OUT_SAVED"

app="$WORK/Stage/Squirrel.app"
mkdir -p "$app/Contents/MacOS"
export COPYFILE_DISABLE=1

echo "==> 组装 Squirrel.app (基线 1.1.2 / 定制版 v$VERSION)..."
for dir in Frameworks Resources SharedSupport; do
  mkdir -p "$app/Contents/$dir"
  rsync -a --exclude '/build/' --exclude '/installation.yaml' --exclude '/user.yaml' --exclude '.DS_Store' \
    "$BASE/Contents/$dir/" "$app/Contents/$dir/"
done
cp "$BASE/Contents/Info.plist" "$BASE/Contents/PkgInfo" "$app/Contents/"
for bin in "$BASE/Contents/MacOS/"rime*; do
  ditto --rsrc "$bin" "$app/Contents/MacOS/$(basename "$bin")"
done
cp "$WORK/rime.pdf" "$app/Contents/Resources/rime.pdf"
cp "$ROOT/LICENSE" "$app/Contents/Resources/LICENSE.txt"
cp "$ROOT/THIRD_PARTY_NOTICES.md" "$app/Contents/Resources/THIRD_PARTY_NOTICES.md"
cp -R "$ROOT/licenses" "$app/Contents/Resources/licenses"

plutil -replace CFBundleShortVersionString -string "$VERSION" "$app/Contents/Info.plist"
plutil -replace SUEnableAutomaticChecks -bool false "$app/Contents/Info.plist"
plutil -replace TISIconIsTemplate -bool true "$app/Contents/Info.plist"
for mode in Hans Hant; do
  key=":ComponentInputModeDict:tsInputModeListKey:im.rime.inputmethod.Squirrel.$mode:TISIconLabels"
  /usr/libexec/PlistBuddy -c "Delete $key" "$app/Contents/Info.plist" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add $key dict" -c "Add $key:Primary string 中" "$app/Contents/Info.plist"
done

echo "==> 编译 Squirrel (arm64, 去除本机路径前缀)..."
build_squirrel "$app/Contents/MacOS/Squirrel"

echo "==> 注入菜单栏与光标双图标资源..."
bash "$ROOT/scripts/split-icons.sh" "$app" "$WORK/plain.pdf"

echo "==> 本地 ad-hoc 签名并严格校验..."
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict "$app"
"$app/Contents/MacOS/Squirrel" --help | grep -q -- '--reload'

unset COPYFILE_DISABLE
main_zip_name="Squirrel-Native-v${VERSION}-arm64.zip"
main_zip_stage="$WORK/$main_zip_name"
ditto -c -k --rsrc --sequesterRsrc --keepParent "$app" "$main_zip_stage"

preview_zip_name="CapsulePreview-v${VERSION}-arm64.zip"
preview_zip_stage="$WORK/$preview_zip_name"

if [[ "$SKIP_TEST" -eq 0 || "$WITH_PREVIEW" -eq 1 ]]; then
  echo "==> 编译独立预览器 CapsulePreview.app (零用户配置依赖)..."
  demo="$WORK/PreviewStage/CapsulePreview.app"
  mkdir -p "$demo/Contents/"{MacOS,Frameworks,Resources}
  cp "$ROOT/preview/Preview.plist" "$demo/Contents/Info.plist"
  plutil -replace CFBundleShortVersionString -string "$VERSION" "$demo/Contents/Info.plist"
  cp "$WORK/rime.pdf" "$demo/Contents/Resources/rime.pdf"
  cp "$BASE/Contents/Resources/Rime.icns" "$demo/Contents/Resources/"
  cp "$LIB/librime.1.dylib" "$demo/Contents/Frameworks/"
  cp "$ROOT/LICENSE" "$demo/Contents/Resources/LICENSE.txt"
  cp "$ROOT/THIRD_PARTY_NOTICES.md" "$demo/Contents/Resources/THIRD_PARTY_NOTICES.md"
  cp -R "$ROOT/licenses" "$demo/Contents/Resources/licenses"

  sed 's/    orderFront(nil)/    if !CommandLine.arguments.contains("--test") { orderFront(nil) }/' \
    "$SRC/sources/SquirrelPanel.swift" > "$WORK/PreviewPanel.swift"
  xcrun swiftc "${common[@]}" -D PREVIEW -module-name CapsulePreview \
    "$SRC/sources/"{BridgingFunctions,CapsulePaging,SquirrelTheme,SquirrelView,SquirrelConfig,UpstreamRelease}.swift \
    "$WORK/PreviewPanel.swift" "$ROOT/preview/Preview.swift" \
    -o "$demo/Contents/MacOS/CapsulePreview"
  codesign --force --sign - --timestamp=none "$demo"
  codesign --verify --deep --strict "$demo"

  if [[ "$SKIP_TEST" -eq 0 ]]; then
    echo "==> 运行多配置与渲染自动化测试 (5/7/9 词、竖排、开关、浅深色)..."
    mkdir -p "$WORK/tests"
    "$demo/Contents/MacOS/CapsulePreview" --test "$WORK/tests"
    if [[ -n "$SAVE_TESTS_DIR" ]]; then
      mkdir -p "$SAVE_TESTS_DIR"
      cp "$WORK/tests/"*.png "$SAVE_TESTS_DIR/"
    fi
  fi

  if [[ "$WITH_PREVIEW" -eq 1 ]]; then
    ditto -c -k --norsrc --keepParent "$demo" "$preview_zip_stage"
  fi
fi

echo "==> 执行发行包隐私与合规扫描..."
verify_targets=("$main_zip_stage")
if [[ "$WITH_PREVIEW" -eq 1 ]]; then
  verify_targets+=("$preview_zip_stage")
fi
bash "$ROOT/scripts/verify-release.sh" "${verify_targets[@]}"

cp "$main_zip_stage" "$OUT/$main_zip_name"
(cd "$OUT" && shasum -a 256 "$main_zip_name" > "${main_zip_name}.sha256")
echo "    已产出: $OUT/$main_zip_name"

if [[ "$WITH_PREVIEW" -eq 1 ]]; then
  cp "$preview_zip_stage" "$OUT/$preview_zip_name"
  (cd "$OUT" && shasum -a 256 "$preview_zip_name" > "${preview_zip_name}.sha256")
  echo "    已产出: $OUT/$preview_zip_name"
fi

report="Build-v${VERSION}-arm64.txt"
(
  echo "version=$VERSION"
  echo "source_mode=$SOURCE_MODE"
  if [[ -e "$ROOT/.git" ]] && revision="$(git -C "$ROOT" rev-parse --verify HEAD 2>/dev/null)"; then
    echo "project_head=$revision"
  else
    echo "project_head=unversioned"
  fi
  echo "squirrel=$SQUIRREL_REV"
  echo "librime=$LIBRIME_REV"
  echo "sparkle=$SPARKLE_REV"
  echo "official_arm64_cdhash_sha256=$BASE_CD_HASH"
  echo "reference_pkg_sha256=$PKG_SHA"
  echo "macOS=$(sw_vers -productVersion) ($(sw_vers -buildVersion))"
  echo "sdk=$(xcrun --sdk macosx --show-sdk-version)"
  xcrun swiftc --version 2>&1
  xcrun clang --version | sed -n '1p'
  echo "preview_requested=$WITH_PREVIEW skip_tests=$SKIP_TEST"
  cd "$ROOT"
  echo "SHA256 build inputs"
  shasum -a 256 VERSION LICENSE THIRD_PARTY_NOTICES.md licenses/SHA256SUMS patches/*.patch icons/*.{m,h} preview/*.{swift,plist} scripts/*.{sh,pl,swift,sha256}
  echo "SHA256 outputs"
  cat "$OUT_SAVED/$main_zip_name.sha256"
  if [[ "$WITH_PREVIEW" == 1 ]]; then cat "$OUT_SAVED/$preview_zip_name.sha256"; fi
) > "$WORK/report"
cp "$WORK/report" "$OUT/$report"
echo "==> 构建、测试与扫描全部通过！未修改系统中的 /Library/Input Methods/Squirrel.app"
