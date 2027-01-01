#!/bin/bash
# No administrator privileges, application launches or real input source changes.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/deploy.sh
TMP="$(mktemp -d "${TMPDIR:-/tmp}/native-test.XXXXXXXX")"
trap 'rm -rf "$TMP"' EXIT
DST="$TMP/Input Methods/Squirrel.app"
BACKUP_ROOT="$TMP/backups"
mkdir -p "$(dirname "$DST")"
ditto -x -k --rsrc "$1" "$TMP/archive"
verify_archive "$1" "$1.sha256"
verify_app "$TMP/archive/Squirrel.app"

# Exercise real macOS text mappings without touching the installed input method.
(
  fixture="$TMP/fixture"
  mkdir -p "$fixture/current/Contents/MacOS"
  printf '%s\n' '#include <unistd.h>' 'int main(void) { sleep(60); return 0; }' |
    xcrun clang -x c - -o "$fixture/current/Contents/MacOS/Squirrel"
  "$fixture/current/Contents/MacOS/Squirrel" &
  child=$!
  trap 'kill "$child" 2>/dev/null || true; wait "$child" 2>/dev/null || true' EXIT
  sleep 0.2
  [[ "$(mapped_pids "$fixture/current")" == "$child" ]]
  mv "$fixture/current" "$fixture/previous"
  ditto "$fixture/previous" "$fixture/current"
  [[ "$(mapped_pids "$fixture/previous")" == "$child" ]]
  other="$(mapped_pids "$fixture/current")"
  [[ -z "$other" ]]
  echo "PASS renamed executable vs identical replacement"
)

# Simulate a restrictive extraction umask and verify the link itself is fixed.
framework="Contents/Frameworks/Sparkle.framework"
links=(Versions/Current Resources Autoupdate Updater.app XPCServices Sparkle)
for link in "${links[@]}"; do
  chmod -h 700 "$TMP/archive/Squirrel.app/$framework/$link"
done
check_links() {
  local link
  for link in "${links[@]}"; do
    [[ "$(stat -f %Lp "$DST/$framework/$link")" == 755 ]]
    [[ "$(readlink "$DST/$framework/$link")" == "$(readlink "$TMP/archive/Squirrel.app/$framework/$link")" ]]
  done
  echo "PASS Sparkle symlink permissions and targets"
}

sudo() {
  case "$1" in
    chown) return 0 ;;
    mv)
      if [[ "$FAULT" == move && "$2" == */new.app ]]; then return 1; fi ;;
    mkdir|rmdir|mktemp|ditto|chmod|rm) ;;
    *) return 1 ;;
  esac
  "$@" || return 1
  if [[ "$1" == mv && "$3" == */previous.app && "$FAULT" == respawn ]]; then
    touch "$TMP/stale"
  fi
  if [[ "$FAULT" == signature && "$1" == mv && "$2" == */new.app ]]; then
    echo modified >> "$DST/Contents/Resources/LICENSE.txt"
  fi
}
xcrun() { :; }
open() { [[ "$2" == "$DST" ]]; }
mapped_pids() {
  case "$1" in
    */previous.app) if [[ -e "$TMP/stale" ]]; then echo 456; fi ;;
    "$DST") if [[ -e "$TMP/running" ]]; then echo 123; fi ;;
  esac
}
session() {
  case "$1" in
    modes)
      if [[ "$FAULT" == modes && ! -f "$DST/Contents/SharedSupport/user.yaml" ]]; then
        echo ""
      else
        echo "im.rime.inputmethod.Squirrel.Hans"
      fi ;;
    check)
      touch "$TMP/running"
      if [[ ! -f "$DST/Contents/SharedSupport/user.yaml" ]]; then
        [[ "$FAULT" != launch ]] || return 1
        if [[ "$FAULT" == wrong_file ]]; then echo 456; return 0; fi
      fi
      echo 123 ;;
    stop)
      case "$2" in
        123) rm -f "$TMP/running" ;;
        456)
          if [[ ! -e "$TMP/registered" ]]; then
            touch "$TMP/registered"
            return 1
          fi
          rm -f "$TMP/stale" ;;
        *) return 1 ;;
      esac ;;
    *) return 1 ;;
  esac
}

# Run a separate process so errexit remains active in both successful and failing deployments.
run_deploy() (
  trap - EXIT
  set -e
  FAULT="$1"
  init_deploy
  [[ "$DST" == "$TMP/Input Methods/Squirrel.app" ]]
  deploy "${2:-$TMP/archive/Squirrel.app}" "${3:-install}"
)
run_deploy none
check_links
run_deploy respawn
[[ -e "$TMP/registered" && ! -e "$TMP/stale" ]]
echo "PASS respawn during replacement"
for fault in move signature launch modes wrong_file; do
  echo fixture > "$DST/Contents/SharedSupport/user.yaml"
  set +e
  run_deploy "$fault"
  result=$?
  set -e
  [[ "$result" != 0 && "$(cat "$DST/Contents/SharedSupport/user.yaml")" == fixture ]]
  [[ ! -e "$TMP/Input Methods/.squirrel-native.lock" ]]
  echo "PASS rollback: $fault"
done
run_deploy none
verify_app "$DST"
archive="$(cat "$BACKUP_ROOT/LATEST")"
prepare_backup "$archive" "$TMP/recovered"
verify_app "$TMP/recovered/Squirrel.app"
test -f "$TMP/recovered/generated/user.yaml"
test ! -e "$BACKUP_ROOT/ORIGINAL"
run_deploy none "$TMP/recovered/Squirrel.app"
check_links
verify_app "$DST"
# A broken installation must not displace a good recovery point.
saved="$(cat "$BACKUP_ROOT/LATEST")"
cp "$BACKUP_ROOT/LATEST" "$BACKUP_ROOT/ORIGINAL"
echo damaged >> "$DST/Contents/Resources/LICENSE.txt"
set +e
run_deploy none
result=$?
set -e
[[ "$result" != 0 ]]
grep -q damaged "$DST/Contents/Resources/LICENSE.txt"
prepare_backup "$saved" "$TMP/healthy"
run_deploy none "$TMP/healthy/Squirrel.app" restore
verify_app "$DST"
[[ "$(cat "$BACKUP_ROOT/LATEST")" == "$saved" ]]
[[ "$(cat "$BACKUP_ROOT/ORIGINAL")" == "$saved" ]]
isolated=("$BACKUP_ROOT"/quarantine/*/Squirrel-backup.zip)
[[ "${#isolated[@]}" == 2 ]]
verify_archive "${isolated[0]}" "$(dirname "${isolated[0]}")/SHA256SUMS.txt"
if (prepare_backup "${isolated[0]}" "$TMP/rejected"); then exit 1; fi
echo "PASS damaged app isolated, valid backup restored, invalid source rejected"
printf 'corrupt' >> "$archive"
if (verify_archive "$archive" "$(dirname "$archive")/SHA256SUMS.txt"); then exit 1; fi
echo "PASS backup cleanup and checksum rejection"
