#!/usr/bin/env bash
# Offline integration tests. util-linux script gives Bash a controlling tty distinct from stdin.
set -euo pipefail
export INSTALLER
INSTALLER=$(cd "$(dirname "$0")/.." && pwd)/public/install
root=$(mktemp -d); trap 'rm -rf -- "$root"' EXIT
cat >"$root/bun" <<'FAKE'
#!/bin/bash
set -eu
case "$*" in
  --version) echo 1.4.5 ;;
  -e*) exit "${OLD_BUN:-0}" ;;
  'add -g @thesiclab/trailcam') echo bun-install >>"$LOG"; [[ ${FAIL_ADD:-0} == 0 ]] || exit 23; /bin/cp "$FIX/cli" "$GLOBAL_BIN/trailcam" ;;
  'pm bin -g') printf '%s\n' "$GLOBAL_BIN" ;;
  *) exit 88 ;;
esac
FAKE
cat >"$root/npm" <<'FAKE'
#!/bin/bash
set -eu
case "$*" in
  'install --global @thesiclab/trailcam')
    echo npm-install >>"$LOG"
    cli="${GLOBAL_BIN%/bin}/lib/node_modules/@thesiclab/trailcam/dist/cli.js"
    /bin/mkdir -p "${cli%/*}"; /bin/cp "$FIX/cli" "$cli"
    if [[ ${STALE_LINK:-0} == 1 ]]; then /bin/cp "$FIX/cli" "$GLOBAL_BIN/trailcam"; else /bin/ln -s "$cli" "$GLOBAL_BIN/trailcam"; fi ;;
  'prefix --global') printf '%s\n' "${GLOBAL_BIN%/bin}" ;;
  *) exit 88 ;;
esac
FAKE
cat >"$root/cli" <<'FAKE'
#!/bin/bash
if [[ $* == 'item17 prepare' ]]; then echo prepare >>"$LOG"; exit "${FAIL_PREPARE:-0}"; fi
[[ $1 == --version ]] && command -v bun >/dev/null || exit 89
echo version >>"$LOG"; echo 'Trailcam test version'
FAKE
cat >"$root/curl" <<'FAKE'
#!/bin/bash
set -eu
[[ $* == "--proto =https --proto-redir =https -fsSL https://bun.com/install -o "* ]] || exit 90
out=${!#}
[[ $out == "$(readlink -f -- "$TMPDIR")"/trailcam-bun.????????/install.sh &&
  $(stat -c '%a' "${out%/*}") == 700 ]] || exit 91
echo download >>"$LOG"
printf '%s\n' 'echo bootstrap >>"$LOG"' '/bin/mkdir -p "$BUN_INSTALL/bin"' '/bin/cp "$FIX/bun" "$BUN_INSTALL/bin/bun"' >"$out"
exit "${FAIL_FETCH:-0}"
FAKE
cat >"$root/uname" <<'FAKE'
#!/bin/bash
case $1 in -s) echo "${OS:-Linux}" ;; -m) echo "${ARCH:-x86_64}" ;; *) exit 88 ;; esac
FAKE
chmod +x "$root"/{bun,npm,cli,curl,uname}
run_case() (
  local name=$1 expected=$2 status=0
  local dir="$root/cases/$name"
  export FIX=$root LOG="$dir/actions" HOME="$dir/home" GLOBAL_BIN="$dir/global/bin"
  export BUN_INSTALL="$HOME/bun with spaces" TMPDIR="$dir/tmp"
  local tools="$dir/tools" out="$dir/output" unsafe='' target_dir="${GLOBAL_BIN%/bin}/lib/node_modules/@thesiclab/trailcam/dist"
  mkdir -p "$tools" "$GLOBAL_BIN" "$HOME" "$TMPDIR"
  : >"$LOG"
  for cmd in bash unzip rm mktemp stat readlink id; do ln -s "$(type -P "$cmd")" "$tools/$cmd"; done
  for cmd in curl uname npm; do ln -s "$FIX/$cmd" "$tools/$cmd"; done
  case $name in present|npm*|broken|old|item17|item17-refused|unsafe-bin|unsafe-parent|upg-bin) ln -s "$FIX/bun" "$tools/bun" ;; esac
  local -a args=(--yes)
  case $name in
    npm-stale) args+=(--npm); export STALE_LINK=1 ;; npm) args+=(--npm) ;; unsupported) export OS=Plan9 ;; arch) export ARCH=s390x ;;
    npm-unsafe-target-dir) args+=(--npm); mkdir -p "$target_dir"; unsafe=$target_dir ;;
    npm-unsafe-target) args+=(--npm); mkdir -p "$target_dir"; unsafe=$target_dir/cli.js; : >"$unsafe" ;;
    unsafe-bin) unsafe=$GLOBAL_BIN ;;
    unsafe-parent) unsafe=${GLOBAL_BIN%/bin} ;;
    unsafe-tmp) unsafe=$TMPDIR ;;
    upg-bin) chmod 0775 "$GLOBAL_BIN" ;;
    sticky-tmp) chmod 1777 "$TMPDIR" ;;
    item17|item17-root) args+=(--with-item17) ;; item17-refused) args+=(--with-item17); export FAIL_PREPARE=1 ;;
    broken) export FAIL_ADD=1 ;; failed-download) export FAIL_FETCH=22 ;; old) export OLD_BUN=1 ;;
  esac
  if [[ -n $unsafe ]]; then chmod 0777 "$unsafe"; fi
  case $name in
    decline|confirm)
      local reply=n; [[ $name != confirm ]] || reply=y
      # Installer text comes from stdin, but only the PTY can answer the question.
      # shellcheck disable=SC2016 # The PTY's shell expands INSTALLER.
      printf '%s\n' "$reply" | env PATH="$tools" SHELL=/bin/bash /usr/bin/script -qec 'bash -s <"$INSTALLER"' /dev/null >"$out" 2>&1 || status=$? ;;
    unattended) printf 'y\n' | env PATH="$tools" /usr/bin/setsid --wait bash "$INSTALLER" >"$out" 2>&1 || status=$? ;;
    *) env PATH="$tools" bash -s -- "${args[@]}" <"$INSTALLER" >"$out" 2>&1 || status=$? ;;
  esac
  local actual; actual=$(paste -sd, "$LOG")
  [[ $actual == "$expected" ]] || { cat "$out" >&2; printf 'FAIL %s: %s, expected %s\n' "$name" "$actual" "$expected" >&2; exit 1; }
  if [[ $expected == *version || ( $name == item17 && $expected == *,prepare ) ]]; then
    if [[ $status != 0 ]] || ! grep -Fq 'Trailcam test version' "$out"; then cat "$out" >&2; exit 1; fi
    [[ $(tail -n 1 "$out" | tr -d '\r') == 'Open a new terminal, then run: trailcam setup' ]] || { cat "$out" >&2; printf 'FAIL %s: no next step\n' "$name" >&2; exit 1; }
  else
    [[ $status != 0 ]] || { printf 'FAIL %s: expected failure\n' "$name" >&2; exit 1; }
  fi
  if [[ -n $unsafe ]] && ! grep -Fq "Trailcam: $unsafe is writable by other users; fix its permissions" "$out"; then
    cat "$out" >&2; printf 'FAIL %s: no permission diagnostic for %s\n' "$name" "$unsafe" >&2; exit 1
  fi
  shopt -s nullglob
  local -a downloads=("$TMPDIR"/trailcam-bun.*)
  if (( ${#downloads[@]} )); then
    printf 'FAIL %s: Bun download was not cleaned up\n' "$name" >&2; exit 1
  fi
  # The supported systems show before the plan, whether or not the person goes ahead.
  case $name in unsupported|arch) ;; *)
    if ! grep -Fq 'Supported: Ubuntu 24.04+ and Debian 13, Linux x64.' "$out" || ! grep -Fq 'Other systems: Trailcam runs; Item 17 will not install.' "$out"; then
      cat "$out" >&2; printf 'FAIL %s: no supported systems line\n' "$name" >&2; exit 1
    fi ;;
  esac
  printf 'ok %s\n' "$name"
)
if [[ $EUID == 0 ]]; then
  run_case present ''
  run_case item17-root ''
  exit 0
fi
run_case present bun-install,version
run_case item17 bun-install,version,prepare
run_case item17-refused bun-install,version,prepare
run_case npm npm-install,version
run_case npm-stale npm-install
run_case bootstrap download,bootstrap,bun-install,version
run_case confirm download,bootstrap,bun-install,version
run_case decline ''
run_case unattended ''
run_case unsupported ''
run_case arch ''
run_case old ''
run_case broken bun-install
run_case failed-download download
run_case unsafe-bin bun-install
run_case unsafe-parent bun-install
run_case npm-unsafe-target-dir npm-install
run_case npm-unsafe-target npm-install
run_case unsafe-tmp ''
run_case sticky-tmp download,bootstrap,bun-install,version
# Ubuntu's umask 002 leaves group write for the user's private group: that is not another user.
if [[ $(id -gn) == "$(id -un)" ]]; then run_case upg-bin bun-install,version; fi
