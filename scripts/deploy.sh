#!/bin/bash
# Shared by install.sh and restore.sh. All validation and app launches run as the desktop user.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DST="/Library/Input Methods/Squirrel.app"
BACKUP_ROOT="$HOME/.local/share/squirrel-native/backups"

fail() { echo "$*" >&2; exit 1; }

verify_app() {
  local app="$1"
  [[ -d "$app" && ! -L "$app" && ! -L "$app/Contents" && -x "$app/Contents/MacOS/Squirrel" ]] || return 1
  [[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" == im.rime.inputmethod.Squirrel ]] || return 1
  [[ "$(plutil -extract CFBundleExecutable raw "$app/Contents/Info.plist")" == Squirrel ]] || return 1
  codesign --verify --deep --strict "$app"
}

verify_archive() {
  local file="$1" manifest="$2" name expected actual
  name="$(basename "$file")"
  [[ -f "$manifest" ]] || fail "找不到校验文件 $manifest"
  expected="$(awk -v n="$name" 'substr($0,67)==n && substr($0,65,2)=="  " {print substr($0,1,64)}' "$manifest")"
  actual="$(shasum -a 256 < "$file")"
  [[ "$expected" == "${actual%% *}" ]] || fail "备份或安装包 SHA256 不符或缺少对应记录，已中止。"
}

prepare_backup() {
  local zip="$1" folder="$2" support item
  verify_archive "$zip" "$(dirname "$zip")/SHA256SUMS.txt"
  ditto -x -k --rsrc "$zip" "$folder"
  local app="$folder/Squirrel.app"
  if ! verify_app "$app" 2>/dev/null; then
    # Only relocate known post-install data in this disposable copy. Never re-sign a backup.
    support="$app/Contents/SharedSupport"
    [[ ! -L "$app" && ! -L "$app/Contents" && ! -L "$support" ]] || fail "备份目录异常"
    mkdir "$folder/generated"
    for item in build installation.yaml user.yaml; do
      if [[ -e "$support/$item" ]]; then mv "$support/$item" "$folder/generated/"; fi
    done
    if ! verify_app "$app" 2>/dev/null; then
      # Only the copy of the *currently installed* app may be quarantined.
      [[ "${3:-}" == current ]] || fail "备份签名无效，已中止。"
      DAMAGED=1
    fi
  fi
}

official_app() {
  codesign -v -R='anchor apple generic and certificate leaf[subject.OU] = "28HU5A7B46"' "$1"
}

record_backup() {
  local dir zip
  mkdir -p "$BACKUP_ROOT"
  dir="$(mktemp -d "$BACKUP_ROOT/$(date +%Y%m%d-%H%M%S).XXXXXXXX")"
  zip="$dir/Squirrel-backup.zip"
  ditto -c -k --rsrc --sequesterRsrc --keepParent "$DST" "$zip"
  (cd "$dir" && shasum -a 256 Squirrel-backup.zip > SHA256SUMS.txt)
  prepare_backup "$zip" "$WORK/rehearsal" current
  if [[ "$DAMAGED" == 1 ]]; then
    mkdir -p "$BACKUP_ROOT/quarantine"
    mv "$dir" "$BACKUP_ROOT/quarantine/"
    echo "当前应用未通过签名检查，已隔离到 $BACKUP_ROOT/quarantine/$(basename "$dir")，保留原备份记录。" >&2
    [[ "$1" == restore ]] || fail "请用 restore.sh 指定已验证的健康备份。"
    return 0
  fi
  printf '%s\n' "$zip" > "$dir/latest"
  mv "$dir/latest" "$BACKUP_ROOT/LATEST"
  if official_app "$WORK/rehearsal/Squirrel.app" 2>/dev/null; then
    printf '%s\n' "$zip" > "$dir/original"
    mv "$dir/original" "$BACKUP_ROOT/ORIGINAL"
  fi
  echo "备份已验证：$zip"
}

# ditto can create 0700 symlinks under a private umask. Once owned by root,
# those links become unreadable to desktop users. Never chmod their targets.
fix_sparkle_links() {
  local app="$1" framework link
  framework="$app/Contents/Frameworks/Sparkle.framework"
  [[ ! -L "$app/Contents/Frameworks" && ! -L "$framework" && ! -L "$framework/Versions" ]] || return 1
  for link in Versions/Current Resources Autoupdate Updater.app XPCServices Sparkle; do
    if [[ -L "$framework/$link" ]]; then
      sudo chmod -h 755 "$framework/$link" || return 1
    fi
  done
}

# lsof selects the actual mapped file (device + inode), even after a rename.
# Treat errors differently from an empty selection.
mapped_pids() {
  local app="$1" result rc
  local binary="$app/Contents/MacOS/Squirrel"
  if [[ ! -f "$binary" ]]; then
    [[ "$DAMAGED" == 1 && "$(session status)" == idle ]] || return 1
    return 0
  fi
  if result="$(/usr/sbin/lsof -nP -a -u "$UID" -d txt -Fp -- "$binary" 2>&1)"; then
    [[ "$result" == p[0-9]* ]] || return 1
    printf '%s\n' "$result" | sed -n 's/^p\([0-9][0-9]*\)$/\1/p'
  else
    rc=$?
    [[ "$rc" == 1 && -z "$result" ]] || { echo "无法核对运行文件：$result" >&2; return 1; }
  fi
}

session() { "$WORK/session" "$@"; }

stop_app() {
  local app="$1" pids pid n requested=" "
  for ((n=0; n<50; n++)); do
    pids="$(mapped_pids "$app")" || return 1
    [[ -n "$pids" ]] || return 0
    for pid in $pids; do
      # A launch may still be registering, or macOS may have started a new PID.
      if [[ "$requested" != *" $pid "* ]] && session stop "$pid"; then
        requested+="$pid "
      fi
    done
    sleep 0.1
  done
  echo "仍有进程加载 $app" >&2
  return 1
}

start_app() {
  local pid
  open -g "$DST" || return 1
  pid="$(session check)" || return 1
  [[ "$pid" =~ ^[0-9]+$ ]] || return 1
  [[ "$(mapped_pids "$DST")" == "$pid" ]] || return 1
}

rollback() {
  # Determine the actual state from the two renames, even if interrupted between commands.
  if [[ -d "$STAGE/previous.app" || ( "$FIRST" == 1 && ! -d "$STAGE/new.app" ) ]]; then
    if [[ -d "$DST" ]]; then
      stop_app "$DST" || return 1
      sudo mv "$DST" "$STAGE/failed.app" || return 1
    fi
    if [[ -d "$STAGE/previous.app" ]]; then
      sudo mv "$STAGE/previous.app" "$DST" || return 1
    fi
  fi
  if [[ -d "$STAGE/failed.app" ]]; then stop_app "$STAGE/failed.app" || return 1; fi
  if [[ "$DAMAGED" == 1 ]]; then
    echo "已回退到损坏的原目录，未启动它。请重新使用健康备份恢复。" >&2
  elif [[ "$BEFORE" == running ]]; then
    start_app || return 1
  fi
  echo "已撤销本次替换。" >&2
}

cleanup() {
  local rc=$?
  trap - EXIT
  trap '' INT TERM HUP
  set +e
  if [[ "$PENDING" == 1 ]] && ! rollback; then
    echo "回退未完成，请保留 $STAGE 和 ${BACKUP_ROOT}，检查旧应用或从备份恢复。" >&2
    rc=1
  elif [[ -n "$STAGE" ]]; then
    sudo rm -rf "$STAGE" || echo "请检查临时目录 $STAGE" >&2
  fi
  if [[ "$LOCKED" == 1 ]]; then sudo rmdir "$LOCK" || echo "请检查锁目录 $LOCK" >&2; fi
  rm -rf "$WORK"
  exit "$rc"
}

init_deploy() {
  [[ "$(uname -m)" == arm64 && "$EUID" != 0 ]] || fail "请用 Apple Silicon Mac 普通登录账户运行，勿用 sudo 启动脚本。"
  WORK="$(mktemp -d "${TMPDIR:-/tmp}/squirrel-deploy.XXXXXXXX")"
  LOCK="$(dirname "$DST")/.squirrel-native.lock"
  LOCKED=0 STAGE="" PENDING=0 FIRST=0 DAMAGED=0
  trap cleanup EXIT
  trap 'exit 130' INT TERM HUP
}

deploy() {
  local src="$1" modes after current
  verify_app "$src" || fail "应用身份或签名检查失败。"
  xcrun swiftc "$ROOT/scripts/session.swift" -o "$WORK/session"
  sudo mkdir "$LOCK" || fail "无法取得安装锁，请检查是否有其他操作正在运行：$LOCK"
  LOCKED=1
  [[ ! -L "$DST" ]] || fail "拒绝替换符号链接"
  if [[ -d "$DST" ]]; then
    record_backup "${2:-install}"
  else
    [[ ! -e "$DST" ]] || fail "目标路径异常"
    FIRST=1
  fi
  STAGE="$(sudo mktemp -d "$(dirname "$DST")/.squirrel-native.XXXXXXXX")"
  sudo ditto --rsrc "$src" "$STAGE/new.app"
  sudo chown -R -P -h root:wheel "$STAGE/new.app"
  sudo chmod 755 "$STAGE"
  fix_sparkle_links "$STAGE/new.app" || fail "无法修正 Sparkle 链接权限"
  verify_app "$STAGE/new.app" || fail "暂存签名校验失败"
  BEFORE=idle
  if [[ "$FIRST" == 0 ]]; then
    current="$(mapped_pids "$DST")"
    if [[ -n "$current" ]]; then BEFORE=running; fi
  fi
  modes="$(session modes)"
  PENDING=1
  if [[ "$FIRST" == 0 ]]; then
    stop_app "$DST" || fail "无法退出当前鼠须管"
    sudo mv "$DST" "$STAGE/previous.app"
  fi
  sudo mv "$STAGE/new.app" "$DST"
  verify_app "$DST" || fail "替换后校验失败"
  # macOS can relaunch the old input method between stop and rename.
  if [[ "$FIRST" == 0 ]]; then
    stop_app "$STAGE/previous.app" || fail "旧版进程仍在运行"
  fi
  start_app || fail "未确认进程实际加载了目标应用"
  if [[ "$FIRST" == 0 ]]; then
    current="$(mapped_pids "$STAGE/previous.app")"
    [[ -z "$current" ]] || fail "检测到旧版进程重新启动"
  fi
  after="$(session modes)"
  [[ -z "$modes" || "$modes" == "$after" ]] || fail "已启用的输入源发生变化"
  PENDING=0
  echo "已验证签名，当前用户的鼠须管进程已加载目标程序。"
  if [[ -z "$after" ]]; then
    echo "尚未启用输入源，请在系统设置 → 键盘 → 输入法中添加鼠须管。"
  else
    echo "已验证输入源：${after}。请切换输入法试打。"
  fi
}
