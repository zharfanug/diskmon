#!/usr/bin/env bash
# diskmon v1.0.0 - https://github.com/zharfanug/diskmon
# SPDX-License-Identifier: GPL-3.0-or-later

TOOL_NAME=diskmon
TOOL_REPO=zharfanug/diskmon
TOOL_VERSION=1.0.0

# Logging and colors.

LOG_FILE=${LOG_FILE:-/tmp/${TOOL_NAME}.log}
LOG_TO_FILE=${LOG_TO_FILE:-false}

# shellcheck disable=SC2034
if [ -t 2 ]; then
  ESC=$(printf '\033')
  R="${ESC}[1;31m"
  G="${ESC}[1;32m"
  Y="${ESC}[1;33m"
  B="${ESC}[1;34m"
  DIM="${ESC}[2m"
  C0="${ESC}[0m"
else
  R='' G='' Y='' B='' DIM='' C0=''
fi

log_format() {
  _zn_level=$1
  shift
  _zn_ts=$(date '+%Y-%m-%d %H:%M:%S %z')
  _zn_msg="$_zn_ts - $_zn_level : $*"

  case $_zn_level in
    WARN)  printf '%s\n' "$_zn_ts - ${Y}WARN${C0} : $*" >&2 ;;
    ERROR) printf '%s\n' "$_zn_ts - ${R}ERROR${C0} : $*" >&2 ;;
    *)     printf '%s\n' "$_zn_msg" ;;
  esac

  if [ "$LOG_TO_FILE" = "true" ]; then
    printf '%s\n' "$_zn_msg" >>"$LOG_FILE"
  fi
}

log()       { log_format INFO "$@"; }
log_warn()  { log_format WARN "$@"; }
log_error() { log_format ERROR "$@"; }

die() {
  log_error "$@"
  exit 1
}

# Dependency guards.

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Required command not found: $1"
}

require_cmd_list() {
  for _zn_cmd do
    require_cmd "$_zn_cmd"
  done
}

is_root() {
  [ "$(id -u)" -eq 0 ]
}

# Downloading release assets and verifying checksums.

# Where release assets come from. ZN_DL_BASE may point to a URL or to a local
# directory holding the same files (offline install).
zn_asset_base() {
  printf '%s\n' "${ZN_DL_BASE:-https://github.com/${TOOL_REPO}/releases/latest/download}"
}

# download URL OUTPUT: curl, falling back to wget. Returns non-zero on failure.
download() {
  _zn_url=$1
  _zn_out=$2

  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --connect-timeout 5 --max-time 60 -o "$_zn_out" "$_zn_url"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO "$_zn_out" --timeout=10 --tries=1 "$_zn_url"
  else
    log_error "Neither curl nor wget is available, please install one of them"
    return 1
  fi
}

# fetch_asset NAME OUTPUT: get one release asset from zn_asset_base.
fetch_asset() {
  _zn_base=$(zn_asset_base)
  if [ -d "$_zn_base" ]; then
    cp "$_zn_base/$1" "$2" 2>/dev/null
  else
    download "$_zn_base/$1" "$2"
  fi
}

# sha256_of FILE: prints the hash, or nothing if no sha256 tool exists.
sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  elif command -v sha256 >/dev/null 2>&1; then
    sha256 -q "$1"
  fi
}

# verify_sha256 FILE HASH_FILE: 0 = verified or skipped (with warning),
# 1 = mismatch.
verify_sha256() {
  _zn_expected=$(awk '{print $1; exit}' "$2" 2>/dev/null)
  if [ -z "$_zn_expected" ]; then
    log_warn "Checksum file is empty, checksum NOT verified"
    return 0
  fi

  _zn_actual=$(sha256_of "$1")
  if [ -z "$_zn_actual" ]; then
    log_warn "No sha256 tool found (sha256sum/shasum/sha256), checksum NOT verified"
    return 0
  fi

  if [ "$_zn_expected" != "$_zn_actual" ]; then
    log_error "Checksum mismatch for ${1##*/} (expected $_zn_expected, got $_zn_actual)"
    return 1
  fi

  log "Checksum verified"
}

# Installing a tool: /opt/<tool> as root, ~/.local/<tool> otherwise.

zn_default_prefix() {
  if is_root; then
    printf '%s\n' "/opt/$TOOL_NAME"
  else
    printf '%s\n' "$HOME/.local/$TOOL_NAME"
  fi
}

# bash build if bash exists, POSIX sh build otherwise.
zn_variant() {
  if command -v bash >/dev/null 2>&1; then
    printf 'bash\n'
  else
    printf 'sh\n'
  fi
}

# zn_realdir DIR: physical path (symlinks and trailing slashes resolved),
# empty if DIR doesn't exist.
zn_realdir() {
  (cd "$1" 2>/dev/null && pwd -P)
}

# zn_path_hint BIN_DIR: warn only when typing the tool's name would NOT run
# the copy in BIN_DIR: either BIN_DIR isn't in PATH, or another copy of the
# tool comes earlier in PATH.
zn_path_hint() {
  _zn_bin=$1
  _zn_want=$(zn_realdir "$_zn_bin")
  _zn_first=
  _zn_first_dir=
  _zn_in_path=

  _zn_old_ifs=$IFS
  IFS=:
  set -f
  for _zn_d in $PATH; do
    [ -n "$_zn_d" ] || continue
    _zn_real=$(zn_realdir "$_zn_d")
    [ -n "$_zn_real" ] || continue
    if [ -z "$_zn_first" ] && [ -f "$_zn_d/$TOOL_NAME" ] && [ -x "$_zn_d/$TOOL_NAME" ]; then
      _zn_first=$_zn_d/$TOOL_NAME
      _zn_first_dir=$_zn_real
    fi
    [ "$_zn_real" = "$_zn_want" ] && _zn_in_path=1
  done
  set +f
  IFS=$_zn_old_ifs

  if [ -n "$_zn_in_path" ]; then
    [ "$_zn_first_dir" = "$_zn_want" ] && return 0
    log_warn "$_zn_first comes earlier in your PATH, so '$TOOL_NAME' runs that copy, not $_zn_bin/$TOOL_NAME"
    log_warn "Move $_zn_bin before $(dirname "$_zn_first") in PATH, or remove the other copy"
    return 0
  fi

  if [ -f "$HOME/.bashrc" ]; then
    # shellcheck disable=SC2088
    _zn_rc="~/.bashrc"
  else
    # shellcheck disable=SC2088
    _zn_rc="~/.profile"
  fi

  log_warn "$_zn_bin is not in your PATH. Add it with:"
  # shellcheck disable=SC2016
  printf '\n  echo '\''export PATH="%s:$PATH"'\'' >> %s\n\n' "$_zn_bin" "$_zn_rc" >&2
  log_warn "Then open a new shell. Install as root to get a /usr/local/bin/$TOOL_NAME link for all users instead."
  if [ -n "$_zn_first" ]; then
    log_warn "Until then, '$TOOL_NAME' runs $_zn_first"
  fi
}

# zn_install_files [PREFIX]: download, verify and swap in the latest release,
# and (as root) link it. The part of an install an old copy runs during -U,
# so keep it small and stable. Everything else belongs in zn_post_update.
zn_install_files() {
  _zn_prefix=${1:-$(zn_default_prefix)}
  _zn_variant=$(zn_variant)
  _zn_asset="$TOOL_NAME.$_zn_variant"
  _zn_bin_dir="$_zn_prefix/bin"
  _zn_target="$_zn_bin_dir/$TOOL_NAME"

  _zn_tmp=$(mktemp -d 2>/dev/null) || die "Could not create a temporary directory"
  # shellcheck disable=SC2064
  trap "rm -rf '$_zn_tmp'" EXIT INT TERM

  log "Downloading $_zn_asset from $(zn_asset_base)"
  fetch_asset "$_zn_asset" "$_zn_tmp/$_zn_asset" || die "Failed to download $_zn_asset"

  if fetch_asset "$_zn_asset.sha256" "$_zn_tmp/$_zn_asset.sha256"; then
    verify_sha256 "$_zn_tmp/$_zn_asset" "$_zn_tmp/$_zn_asset.sha256" || die "Aborting install, nothing was changed"
  else
    log_warn "Could not get $_zn_asset.sha256, checksum NOT verified"
  fi

  mkdir -p "$_zn_bin_dir" || die "Could not create $_zn_bin_dir"
  if is_root; then
    # Explicit modes: a hardened umask (e.g. 027) would otherwise leave
    # these 750 and block other users from running the tool.
    chmod 755 "$_zn_prefix" "$_zn_bin_dir" || die "Could not set permissions on $_zn_prefix"
  fi

  # Copy beside the target, then rename: replaces atomically, even while
  # the old copy is running (self-update).
  cp "$_zn_tmp/$_zn_asset" "$_zn_target.new" || die "Could not write to $_zn_bin_dir"
  chmod 755 "$_zn_target.new"
  mv -f "$_zn_target.new" "$_zn_target" || die "Could not install $_zn_target"
  log "Installed $_zn_target ($_zn_variant build)"

  if is_root; then
    ln -sf "$_zn_target" "/usr/local/bin/$TOOL_NAME" || die "Could not link /usr/local/bin/$TOOL_NAME"
    log "Linked /usr/local/bin/$TOOL_NAME"
  fi

  rm -rf "$_zn_tmp"
  trap - EXIT INT TERM
}

# zn_install: fresh install from install.sh (always the newest code).
zn_install() {
  zn_install_files
  is_root || zn_path_hint "$(zn_default_prefix)/bin"
}

# Self-update (-U).

# zn_ver_gt A B: true if version A is newer than B (X.Y.Z, optional "v").
zn_ver_gt() {
  awk -v a="${1#v}" -v b="${2#v}" 'BEGIN {
    na = split(a, x, "."); nb = split(b, y, ".")
    n = na > nb ? na : nb
    for (i = 1; i <= n; i++) {
      if (x[i] + 0 > y[i] + 0) exit 0
      if (x[i] + 0 < y[i] + 0) exit 1
    }
    exit 1
  }'
}

zn_latest_version() {
  _zn_vf=$(mktemp 2>/dev/null) || return 1
  if fetch_asset VERSION "$_zn_vf"; then
    tr -d ' \r\n' <"$_zn_vf"
    rm -f "$_zn_vf"
  else
    rm -f "$_zn_vf"
    return 1
  fi
}

zn_self_update() {
  _zn_self=$(readlink -f "$0" 2>/dev/null) || _zn_self=$0
  _zn_prefix=${_zn_self%/bin/*}

  if [ "$_zn_self" != "$_zn_prefix/bin/$TOOL_NAME" ]; then
    die "$_zn_self is not an installed copy, use the install script instead"
  fi

  if [ ! -w "$_zn_prefix/bin" ]; then
    case $_zn_prefix in
      /opt/*) die "No write access to $_zn_prefix/bin, run as root: sudo $TOOL_NAME -U" ;;
      *) die "No write access to $_zn_prefix/bin, run -U as the user who installed it" ;;
    esac
  fi

  _zn_latest=$(zn_latest_version) || die "Could not get the latest version"
  case $_zn_latest in
    ''|*[!0-9.]*|.*|*.|*..*) die "Got an invalid latest version ('$(printf '%.40s' "$_zn_latest")'), check your network or proxy" ;;
  esac

  if ! zn_ver_gt "$_zn_latest" "$TOOL_VERSION"; then
    log "$TOOL_NAME v$TOOL_VERSION is up to date"
    return 0
  fi

  log "Updating $TOOL_NAME v$TOOL_VERSION -> v$_zn_latest"
  zn_install_files "$_zn_prefix"

  _zn_new="$_zn_prefix/bin/$TOOL_NAME"
  _zn_now=$("$_zn_new" -v 2>/dev/null)
  if [ "$_zn_now" != "$TOOL_NAME v$_zn_latest" ]; then
    die "Update finished but the installed copy reports '${_zn_now:-nothing}', expected v$_zn_latest"
  fi

  # Hand over: the rest of the update runs in the NEW version's code.
  exec "$_zn_new" --post-update "$TOOL_VERSION"
}

# zn_post_update OLD_VERSION: runs in the new copy right after -U swapped it
# in. Tools can define tool_post_update OLD_VERSION for config migrations,
# service restarts, cleanup.
zn_post_update() {
  _zn_old=$1
  [ -n "$_zn_old" ] || die "--post-update needs the previous version"

  _zn_self=$(readlink -f "$0" 2>/dev/null) || _zn_self=$0
  _zn_prefix=${_zn_self%/bin/*}

  if command -v tool_post_update >/dev/null 2>&1; then
    tool_post_update "$_zn_old" \
      || die "Post-update step failed, fix the problem and run: $TOOL_NAME --post-update $_zn_old"
  fi

  is_root || zn_path_hint "$_zn_prefix/bin"
  log "Updated to v$TOOL_VERSION"
}

# Options every tool shares. Each tool defines show_help and calls
# zn_common_opt "$@" before parsing its own arguments.

zn_help_common() {
  cat <<EOF
  -U            Update to the latest release
  -v, --version Show version
  -h, --help    Show this help
EOF
}

zn_common_opt() {
  case $1 in
    -h|--help)
      show_help
      exit 0
      ;;
    -v|--version)
      printf '%s v%s\n' "$TOOL_NAME" "$TOOL_VERSION"
      exit 0
      ;;
    -U)
      zn_self_update
      exit $?
      ;;
    --post-update)
      # Internal, not in help: run by the previous version after -U.
      zn_post_update "$2"
      exit $?
      ;;
  esac
}

# diskmon: watch disk usage of a path and warn past a threshold, as a
# systemd service per watched path.

UNIT_DIR=/etc/systemd/system
LEGACY_DIR=/etc/diskmon
MARKER='# diskmon: '

show_help() {
  cat <<EOF
Usage: $TOOL_NAME add NAME [-f PATH] [-t THRESHOLD] [-i INTERVAL]
       $TOOL_NAME ls
       $TOOL_NAME rm NAME
       $TOOL_NAME -x [-f PATH] [-t THRESHOLD] [-i INTERVAL]

Check disk usage of PATH every INTERVAL and log a warning when it reaches
THRESHOLD percent. Each watched path runs as systemd service diskmon@NAME;
see its log with: journalctl -u diskmon@NAME

Commands:
  add NAME      Create (or replace) and start service diskmon@NAME (root)
  ls            List diskmon services and their state
  rm NAME       Stop and remove service diskmon@NAME (root)
  -x            Run the check loop in the foreground (Ctrl-C to stop);
                exactly what a service runs, so it doubles as a dry run

Settings:
  -f PATH       Path to check (default: /)
  -t THRESHOLD  Warn at this usage percent, 1-100 (default: 85)
  -i INTERVAL   How often: a number with optional s, m, h or d
                (default: 1h; plain number = seconds)

NAME may contain letters, digits, '_' and '-'.

Options:
$(zn_help_common)

Examples:
  $TOOL_NAME -x -f /var -t 80 -i 5s
  $TOOL_NAME add var -f /var -t 80 -i 5m
  $TOOL_NAME ls
  $TOOL_NAME rm var
EOF
}

self_path() {
  readlink -f "$0" 2>/dev/null || printf '%s\n' "$0"
}

is_installed_copy() {
  _self=$(self_path)
  [ "$_self" = "${_self%/bin/*}/bin/$TOOL_NAME" ]
}

# Settings live next to the installed copy: $PREFIX/conf.
conf_dir() {
  _self=$(self_path)
  if is_installed_copy; then
    printf '%s/conf\n' "${_self%/bin/*}"
  else
    printf '%s/conf\n' "$(zn_default_prefix)"
  fi
}

validate_name() {
  case $1 in
    ''|*[!A-Za-z0-9_-]*) die "Invalid NAME (letters, digits, '_' and '-' only): '$1'" ;;
  esac
}

require_root() {
  is_root || die "'$TOOL_NAME $1' must be run as root"
}

require_systemd() {
  command -v systemctl >/dev/null 2>&1 || die "systemctl not found: services need systemd (use -x to run in the foreground)"
}

to_seconds() {
  _num=${1%[smhd]}
  case $_num in
    ''|*[!0-9]*) die "Invalid interval: $1 (e.g. 30s, 5m, 1h, 1d)" ;;
  esac
  case $1 in
    "$_num"|"${_num}s") _secs=$_num ;;
    "${_num}m") _secs=$((_num * 60)) ;;
    "${_num}h") _secs=$((_num * 3600)) ;;
    "${_num}d") _secs=$((_num * 86400)) ;;
    *) die "Invalid interval: $1 (e.g. 30s, 5m, 1h, 1d)" ;;
  esac
  [ "$_secs" -ge 1 ] || die "Interval must be at least 1 second: $1"
  printf '%s\n' "$_secs"
}

# parse_settings ARGS...: sets FS_PATH, THRESHOLD, INTERVAL, INTERVAL_SECS.
parse_settings() {
  FS_PATH=/ THRESHOLD=85 INTERVAL=1h
  while [ $# -gt 0 ]; do
    case $1 in
      -f|-t|-i)
        [ $# -ge 2 ] || die "$1 needs a value"
        case $1 in
          -f) FS_PATH=$2 ;;
          -t) THRESHOLD=$2 ;;
          -i) INTERVAL=$2 ;;
        esac
        shift 2
        ;;
      *) die "Unknown option: $1 (see $TOOL_NAME -h)" ;;
    esac
  done

  [ -e "$FS_PATH" ] || die "Path does not exist: $FS_PATH"
  case $FS_PATH in
    *[!A-Za-z0-9/_.,:@+=~-]*)
      die "Path has characters that can't go in a systemd unit (spaces, quotes, \$ % ; \\): $FS_PATH" ;;
  esac
  case $THRESHOLD in
    ''|*[!0-9]*) die "Invalid threshold (1-100): $THRESHOLD" ;;
  esac
  { [ "$THRESHOLD" -ge 1 ] && [ "$THRESHOLD" -le 100 ]; } || die "Invalid threshold (1-100): $THRESHOLD"
  INTERVAL_SECS=$(to_seconds "$INTERVAL") || exit 1
}

usage_pct() {
  df -P "$1" 2>/dev/null | awk 'NR == 2 { sub(/%/, "", $5); print $5 }'
}

check_once() {
  _pct=$(usage_pct "$FS_PATH")
  case $_pct in
    ''|*[!0-9]*) log_error "$FS_PATH: could not read disk usage"; return 1 ;;
  esac
  if [ "$_pct" -ge "$THRESHOLD" ]; then
    log_warn "$FS_PATH: ${_pct}% used (threshold ${THRESHOLD}%)"
  else
    log "$FS_PATH: ${_pct}% used (threshold ${THRESHOLD}%)"
  fi
}

cmd_exec() {
  parse_settings "$@"
  require_cmd_list df awk sleep
  log "Checking $FS_PATH every $INTERVAL, warning at ${THRESHOLD}%"

  # Sleep in the background and wait for it: a shell only handles a signal
  # once its foreground command ends, so a plain `sleep 3600` would delay a
  # stop by up to an hour (and leave the sleep running).
  _sleep_pid=
  trap '[ -n "$_sleep_pid" ] && kill "$_sleep_pid" 2>/dev/null; log "Stopped"; exit 0' INT TERM HUP
  while :; do
    check_once
    sleep "$INTERVAL_SECS" &
    _sleep_pid=$!
    wait "$_sleep_pid"
    _sleep_pid=
  done
}

cmd_add() {
  NAME=$1
  validate_name "$NAME"
  shift
  parse_settings "$@"
  require_root add
  require_systemd
  is_installed_copy || die "Services must run an installed $TOOL_NAME, not $(self_path) (install it first, see $TOOL_NAME -h)"

  _conf_dir=$(conf_dir)
  _unit=$UNIT_DIR/diskmon@$NAME.service
  _self=$(self_path)
  mkdir -p "$_conf_dir" || die "Could not create $_conf_dir"
  chmod 755 "$_conf_dir"

  printf '# Managed by diskmon. Do not edit by hand; use: %s add %s ...\n%spath=%s threshold=%s interval=%s\n' \
    "$TOOL_NAME" "$NAME" "$MARKER" "$FS_PATH" "$THRESHOLD" "$INTERVAL" >"$_conf_dir/$NAME" \
    || die "Could not write $_conf_dir/$NAME"
  chmod 644 "$_conf_dir/$NAME"

  cat >"$_unit.new" <<EOF || die "Could not write $_unit"
# Managed by diskmon. Do not edit by hand; use: $TOOL_NAME add $NAME ...
[Unit]
Description=diskmon ($NAME): $FS_PATH, warn at $THRESHOLD%, every $INTERVAL
After=local-fs.target

[Service]
Type=simple
ExecStart=$_self -x -f $FS_PATH -t $THRESHOLD -i $INTERVAL
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
  chmod 644 "$_unit.new" || die "Could not write $_unit"
  mv -f "$_unit.new" "$_unit" || die "Could not write $_unit"

  systemctl daemon-reload || die "systemctl daemon-reload failed"
  systemctl enable -q "diskmon@$NAME.service" || die "Could not enable diskmon@$NAME"
  systemctl restart "diskmon@$NAME.service" || die "Could not start diskmon@$NAME (see: journalctl -u diskmon@$NAME)"
  log "Started diskmon@$NAME: $FS_PATH, warn at $THRESHOLD%, every $INTERVAL"
  log "Log: journalctl -u diskmon@$NAME"
}

# Prints "NAME<TAB>FILE" for every instance, current and legacy (/etc/diskmon).
list_instances() {
  for _f in "$(conf_dir)"/* "$LEGACY_DIR"/*; do
    [ -f "$_f" ] || continue
    grep -q "^$MARKER" "$_f" 2>/dev/null || continue
    printf '%s\t%s\n' "${_f##*/}" "$_f"
  done
}

meta() {
  sed -n "s/^${MARKER}//p" "$1" | tr ' ' '\n' | sed -n "s/^$2=//p"
}

cmd_ls() {
  [ $# -eq 0 ] || die "ls takes no arguments"
  list_instances | while IFS="$(printf '\t')" read -r _name _file; do
    _state=-
    if command -v systemctl >/dev/null 2>&1; then
      _state=$(systemctl is-active "diskmon@$_name.service" 2>/dev/null) || true
      [ -n "$_state" ] || _state=unknown
    fi
    _p=$(meta "$_file" path)
    _pct=$(usage_pct "$_p")
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$_name" "$_p" "${_pct:+$_pct%}" "$(meta "$_file" threshold)%" \
      "$(meta "$_file" interval)" "$_state"
  done | awk -F '\t' '
    { for (i = 1; i <= 6; i++) { c[NR, i] = $i; if (length($i) > w[i]) w[i] = length($i) } }
    END {
      if (NR == 0) { print "No diskmon services"; exit }
      split("NAME PATH USED WARN EVERY STATE", h, " ")
      for (i = 1; i <= 6; i++) if (length(h[i]) > w[i]) w[i] = length(h[i])
      fmt = "%-" w[1] "s  %-" w[2] "s  %" w[3] "s  %" w[4] "s  %-" w[5] "s  %s\n"
      printf fmt, h[1], h[2], h[3], h[4], h[5], h[6]
      for (r = 1; r <= NR; r++) printf fmt, c[r, 1], c[r, 2], c[r, 3], c[r, 4], c[r, 5], c[r, 6]
    }'
}

cmd_rm() {
  [ $# -eq 1 ] || die "Usage: $TOOL_NAME rm NAME"
  validate_name "$1"
  require_root rm
  _file=$(list_instances | awk -F '\t' -v n="$1" '$1 == n { print $2; exit }')
  [ -n "$_file" ] || die "No diskmon service named '$1' (see: $TOOL_NAME ls)"

  if command -v systemctl >/dev/null 2>&1; then
    systemctl disable -q --now "diskmon@$1.service" 2>/dev/null || true
  fi
  rm -f "$UNIT_DIR/diskmon@$1.service" "$_file" || die "Could not remove diskmon@$1"
  if command -v systemctl >/dev/null 2>&1; then
    systemctl daemon-reload || true
    systemctl reset-failed "diskmon@$1.service" 2>/dev/null || true
  fi
  log "Stopped and removed diskmon@$1"
}

# After -U: running services still execute the old code until restarted.
tool_post_update() {
  _names=$(list_instances | cut -f1)
  [ -n "$_names" ] || return 0
  if ! is_root || ! command -v systemctl >/dev/null 2>&1; then
    log_warn "Running diskmon services use the old version until restarted: sudo systemctl restart 'diskmon@*'"
    return 0
  fi
  for _n in $_names; do
    if systemctl is-active -q "diskmon@$_n.service" 2>/dev/null; then
      systemctl restart "diskmon@$_n.service" || return 1
      log "Restarted diskmon@$_n"
    fi
  done
}

main() {
  zn_common_opt "$@"
  case $1 in
    add)
      shift
      [ $# -ge 1 ] || die "Usage: $TOOL_NAME add NAME [-f PATH] [-t THRESHOLD] [-i INTERVAL]"
      cmd_add "$@"
      ;;
    ls) shift; cmd_ls "$@" ;;
    rm) shift; cmd_rm "$@" ;;
    -x) shift; cmd_exec "$@" ;;
    "") show_help >&2; exit 1 ;;
    *) die "Unknown command: $1 (see $TOOL_NAME -h)" ;;
  esac
}

main "$@"
