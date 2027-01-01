#!/bin/bash
set -euo pipefail

source "$(dirname "$0")/deploy.sh"
usage() {
  cat <<'EOF'
Usage: bash scripts/install.sh <Squirrel-Native-*.zip | Squirrel.app>

安全安装定制版鼠须管到 /Library/Input Methods/Squirrel.app：
- ZIP 需要同名 .sha256 文件。校验 Apple Silicon 主机、签名及进程
- 替换前自动备份现有 Squirrel.app 到 ~/.local/share/squirrel-native/backups/
- 不修改个人词频库（~/Library/Rime/*.userdb），不覆盖已有的 squirrel.custom.yaml
- 安装失败时自动回退到原版本
- 默认不改动 CursorUIViewService 系统偏好（如需启用双图标，另行运行 scripts/cursor-icon.sh enable）
EOF
}

if [[ $# -lt 1 || "$1" == "-h" || "$1" == "--help" ]]; then
  usage
  exit 0
fi

init_deploy
INPUT="$1"
if [[ -f "$INPUT" && "$INPUT" == *.zip ]]; then
  verify_archive "$INPUT" "$INPUT.sha256"
  ditto -x -k --rsrc "$INPUT" "$WORK/unpacked"
  SRC="$WORK/unpacked/Squirrel.app"
elif [[ -d "$INPUT" && "$(basename "$INPUT")" == "Squirrel.app" ]]; then
  SRC="$INPUT"
else
  echo "请传入 Squirrel-Native-*.zip 或 Squirrel.app 目录" >&2
  exit 2
fi

deploy "$SRC"
echo "==> 安装成功！"
RIME_CUSTOM="$HOME/Library/Rime/squirrel.custom.yaml"
if [[ ! -f "$RIME_CUSTOM" ]]; then
  echo "提示：未检测到 ${RIME_CUSTOM}，可复制示例配置后重新部署："
  echo "  cp \"$ROOT/config/squirrel.custom.example.yaml\" \"$RIME_CUSTOM\""
else
  echo "提示：已保留你原有的 $RIME_CUSTOM 与个人词频库；如需开启或微调开关，请参考 config/squirrel.custom.example.yaml。"
fi
echo "提示：独立光标图标默认未启用，如需开启（实验性），可运行："
echo "  bash \"$ROOT/scripts/cursor-icon.sh\" enable"
