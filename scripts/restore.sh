#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/deploy.sh"

case "${1:-}" in
  -h|--help)
    echo "Usage: bash scripts/restore.sh [--original | path/to/Squirrel-backup.zip]"
    echo "默认恢复最近一次替换前的版本。--original 恢复最近一次验证过开发者签名的官方备份。"
    echo "手动指定 ZIP 时需保留同目录 SHA256SUMS.txt。仅替换应用，不覆盖个人配置和词库。"
    exit 0 ;;
  '') record=LATEST ;;
  --original) record=ORIGINAL ;;
  *) record="" ;;
esac

init_deploy
if [[ -n "$record" ]]; then
  [[ -f "$BACKUP_ROOT/$record" ]] || fail "找不到 $record 记录，请手动指定备份 ZIP。"
  IFS= read -r archive < "$BACKUP_ROOT/$record"
else
  archive="$1"
fi
[[ -f "$archive" ]] || fail "备份文件不存在：$archive"
prepare_backup "$archive" "$WORK/unpacked"
if [[ "$record" == ORIGINAL ]]; then
  official_app "$WORK/unpacked/Squirrel.app" || fail "该记录未通过官方开发者签名检查。"
fi
deploy "$WORK/unpacked/Squirrel.app" restore
echo "已恢复应用。如需撤销光标语言设置，请运行 bash scripts/cursor-icon.sh disable"
