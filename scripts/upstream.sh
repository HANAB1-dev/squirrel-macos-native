#!/bin/bash
# Sourced by build.sh. These pins also apply to the network-free build.
SQUIRREL_REV=876adebaf2f612951dcdca8a591de65401222b9a
LIBRIME_REV=a251145d3aafa33871824a40bbec04c966bd8b56
SPARKLE_REV=41847a58cdef7506b257591fcca6f9495df591d4
PKG_SHA=614746013212937623d5bbab9901e9c43d1ec937aa32307d6b6092a05e308287
BASE_CD_HASH=203f4eb7198c30fe243da9162793ee5fc6a440f802fc9af600f970ad246f1000

check_revision() {
  [[ "$(git -C "$1" rev-parse HEAD)" == "$2" ]] || {
    echo "上游提交与锁定版本不符：$2" >&2
    return 1
  }
}

export_source() {
  local repo="$1" dest="$2" revision="$3"
  check_revision "$repo" "$revision"
  git -C "$repo" diff --quiet HEAD --ignore-submodules=all -- || {
    echo "上游源码有未提交的修改，拒绝构建。" >&2
    return 1
  }
  mkdir -p "$dest"
  # Exclude untracked/ignored local files, even if a compiler glob would match them.
  # BSD tar can stop at the end marker while git is writing padding (SIGPIPE).
  local archive="$WORK/$revision.tar"
  git -C "$repo" archive --format=tar --output="$archive" "$revision"
  tar -xf "$archive" -C "$dest"
}

prepare_sources() {
  local checkout
  if [[ -n "${SQUIRREL_SRC:-}" ]]; then
    checkout="$SQUIRREL_SRC"
    SOURCE_MODE=local-git
  elif [[ -n "${SOURCES_DIR:-}" ]]; then
    SOURCE_MODE=offline
    (cd "$SOURCES_DIR" && shasum -a 256 -c "$ROOT/scripts/upstream.sha256")
    tar -xzf "$SOURCES_DIR/Squirrel-1.1.2.tar.gz" -C "$SRC"
    for comp in Sparkle librime; do
      mkdir -p "$SRC/$comp"
      tar -xzf "$SOURCES_DIR/$comp.tar.gz" -C "$SRC/$comp"
    done
    return
  elif [[ "$FETCH" == 1 ]]; then
    SOURCE_MODE=fetch
    checkout="$WORK/checkout"
    git clone --depth 1 --branch 1.1.2 https://github.com/rime/squirrel.git "$checkout"
    check_revision "$checkout" "$SQUIRREL_REV"
    git -C "$checkout" submodule update --init --depth 1 librime Sparkle
  else
    echo "请指定 --fetch、SQUIRREL_SRC 或 SOURCES_DIR。" >&2
    return 1
  fi
  export_source "$checkout" "$SRC" "$SQUIRREL_REV"
  export_source "$checkout/librime" "$SRC/librime" "$LIBRIME_REV"
  export_source "$checkout/Sparkle" "$SRC/Sparkle" "$SPARKLE_REV"
}

check_base() {
  local app="$1" hash
  [[ -d "$app" && "$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")" == 1.1.2 ]] || return 1
  hash="$(codesign -dvvv --arch arm64 "$app" 2>&1 | awk '/^CandidateCDHashFull sha256=/{print $2}')"
  [[ "$hash" == "sha256=$BASE_CD_HASH" ]] || return 1
  codesign --verify --deep --strict -R='anchor apple generic and identifier "im.rime.inputmethod.Squirrel" and certificate leaf[subject.OU] = "28HU5A7B46"' "$app"
}

prepare_base() {
  local clean="$WORK/base/Squirrel.app"
  if [[ -d "$BASE" ]]; then
    # ditto preserves the extended-attribute signature of the rime-install script.
    ditto --rsrc "$BASE" "$clean"
    local support="$clean/Contents/SharedSupport" item
    [[ ! -L "$clean" && ! -L "$clean/Contents" && ! -L "$support" ]] || return 1
    for item in build installation.yaml user.yaml; do
      if [[ -e "$support/$item" ]]; then mv "$support/$item" "$WORK/base/$item"; fi
    done
    if check_base "$clean"; then BASE="$clean"; return; fi
  fi
  if [[ "$FETCH" != 1 || -n "${SQUIRREL_BASE:-}" ]]; then
    echo "基础应用未通过官方 1.1.2 签名及摘要校验。请指定官方 SQUIRREL_BASE 或取消该变量并使用 --fetch。" >&2
    return 1
  fi
  echo "==> 获取官方 1.1.2 基础包（只解包，不安装）"
  curl -fSL --retry 2 -o "$WORK/base.pkg" https://github.com/rime/squirrel/releases/download/1.1.2/Squirrel-1.1.2.pkg
  (cd "$WORK" && echo "$PKG_SHA  base.pkg" | shasum -a 256 -c -)
  pkgutil --expand-full "$WORK/base.pkg" "$WORK/expanded"
  BASE="$WORK/expanded/Payload/Squirrel.app"
  check_base "$BASE" || { echo "官方基础包签名或摘要校验失败" >&2; return 1; }
}
