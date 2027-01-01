#!/bin/bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: bash scripts/verify-release.sh <archive.zip> [archive2.zip ...]" >&2
  exit 2
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/squirrel-verify.XXXXXXXX")"
trap 'rm -rf "$WORK"' EXIT

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FAILED=0

for archive in "$@"; do
  echo "==> 检查发行包: $(basename "$archive")"
  test -f "$archive" || { echo "FAIL: 文件不存在 $archive" >&2; exit 1; }
  archive_failed=0

  # 1. File list scan: ensure no personal Rime data or dicts leaked
  list_out="$(unzip -Z1 "$archive")"
  if printf '%s\n' "$list_out" | grep -iE '(userdb|\.custom\.yaml|custom_phrase|installation\.yaml|user\.yaml|rime_ice|\.table\.bin|\.prism\.bin|\.reverse\.bin|\.lua$)' >/dev/null; then
    echo "FAIL: 压缩包内发现疑似个人配置或词典文件:" >&2
    printf '%s\n' "$list_out" | grep -iE '(userdb|\.custom\.yaml|custom_phrase|installation\.yaml|user\.yaml|rime_ice|\.table\.bin|\.prism\.bin|\.reverse\.bin|\.lua$)' >&2
    archive_failed=1
  fi

  dir="$WORK/$(basename "$archive" .zip)"
  mkdir -p "$dir"
  ditto -x -k --rsrc "$archive" "$dir"

  app="$(find "$dir" -maxdepth 2 -name '*.app' -print -quit)"
  if [[ -z "$app" ]]; then
    echo "FAIL: 未在压缩包中找到 .app" >&2
    FAILED=1
    continue
  fi

  # 2. Code signature verification
  if ! codesign --verify --deep --strict "$app"; then
    echo "FAIL: 签名校验失败: $app" >&2
    archive_failed=1
  fi

  # Check all shipped files without treating short account names as substrings.
  if ! /usr/bin/perl "$ROOT/scripts/check-paths.pl" "$ROOT/scripts/vendor-paths.sha256" "$app"; then
    archive_failed=1
  fi
  res="$app/Contents/Resources"
  if ! cmp -s "$ROOT/LICENSE" "$res/LICENSE.txt" ||
     ! cmp -s "$ROOT/THIRD_PARTY_NOTICES.md" "$res/THIRD_PARTY_NOTICES.md" ||
     ! cmp -s "$ROOT/licenses/SHA256SUMS" "$res/licenses/SHA256SUMS" ||
     ! (cd "$res/licenses" && shasum -a 256 -c SHA256SUMS >/dev/null); then
    echo "FAIL: 许可证或第三方声明不完整" >&2
    archive_failed=1
  fi

  # 4. Squirrel.app specific checks
  if [[ "$(basename "$app")" == "Squirrel.app" ]]; then
    auto_check="$(plutil -extract SUEnableAutomaticChecks raw "$app/Contents/Info.plist" || true)"
    if [[ "$auto_check" != "false" ]]; then
      echo "FAIL: SUEnableAutomaticChecks 应为 false（当前: ${auto_check}）" >&2
      archive_failed=1
    fi
    is_tpl="$(plutil -extract TISIconIsTemplate raw "$app/Contents/Info.plist" || true)"
    if [[ "$is_tpl" != "true" ]]; then
      echo "FAIL: TISIconIsTemplate 应为 true（当前: ${is_tpl}）" >&2
      archive_failed=1
    fi
    if [[ ! -f "$app/Contents/Resources/zh_HK.lproj/SquirrelMode.pdf" ]]; then
      echo "FAIL: 缺少光标分流图标 zh_HK.lproj/SquirrelMode.pdf" >&2
      archive_failed=1
    fi
  fi

  if [[ "$archive_failed" -eq 0 ]]; then
    echo "    OK: $(basename "$archive")"
  else
    FAILED=1
  fi
done

if [[ "$FAILED" -ne 0 ]]; then
  echo "发行包校验未通过！" >&2
  exit 1
fi
echo "全部发行包校验通过（签名、隐私路径、词库隔离、合规文件）。"
