#!/bin/bash
set -euo pipefail

DOMAIN="com.apple.TextInputUI.xpc.CursorUIViewService"
KEY="AppleLanguages"
STATE_DIR="${HOME}/.local/share/squirrel-native/cursor-lang-backup"
PLIST_BACKUP="$STATE_DIR/original.plist"
UNSET_MARKER="$STATE_DIR/was_unset"

usage() {
  cat <<'EOF'
Usage: bash scripts/cursor-icon.sh <status|enable|disable>

管理实验性的「菜单栏 / 光标浮标双图标分流」系统偏好：
  status   查看当前 CursorUIViewService 的 AppleLanguages 设置与备份状态
  enable   先备份原有设置，再将 CursorUIViewService 语言设为 zh-Hant-HK（需注销重登生效）
  disable  精确还原启用前备份的原有设置（若原先未设置则删除该键；需注销重登生效）

注意：该设置仅针对当前 macOS 账户的 CursorUIViewService 生效，其他支持香港繁体资源的
光标提示也可能显示繁体。系统语言和 Rime 输入方案不受影响。
EOF
}

cmd="${1:-}"
case "$cmd" in
  status)
    echo "Domain: $DOMAIN ($KEY)"
    if defaults read "$DOMAIN" "$KEY" 2>/dev/null; then
      true
    else
      echo "(未设置，使用系统默认)"
    fi
    if [[ -f "$PLIST_BACKUP" ]]; then
      echo "备份状态: 已备份原有自定义设置 ($PLIST_BACKUP)"
    elif [[ -f "$UNSET_MARKER" ]]; then
      echo "备份状态: 启用前为系统默认（未设置）"
    else
      echo "备份状态: 无备份记录"
    fi
    ;;
  enable|disable)
    [[ "$EUID" != 0 ]] || { echo "请使用普通登录账户运行" >&2; exit 1; }
    umask 077
    mkdir -p "$STATE_DIR"
    mkdir "$STATE_DIR/lock" || { echo "请检查是否有操作正在进行：$STATE_DIR/lock" >&2; exit 1; }
    trap 'rmdir "$STATE_DIR/lock"' EXIT
    xcrun swift "$(dirname "$0")/cursor-preference.swift" "$DOMAIN" "$PLIST_BACKUP" "$UNSET_MARKER" "$cmd"
    echo "已更新光标提示语言设置，请注销并重新登录 macOS 生效。"
    ;;
  *)
    usage
    exit 2
    ;;
esac
