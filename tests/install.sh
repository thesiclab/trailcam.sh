#!/usr/bin/env bash
# Offline integration tests. util-linux script gives Bash a controlling tty distinct from stdin.
set -euo pipefail
export INSTALLER
INSTALLER=$(cd "$(dirname "$0")/.." && pwd)/public/install
root=$(mktemp -d); trap 'rm -rf -- "$root"' EXIT
# shellcheck disable=SC1112 # The approved text uses typographic quotes.
notice='Beta software. Bugs or unexpected behavior may interrupt work or cause data loss. Test in an isolated environment, keep backups, and don’t rely on it for critical workloads. Provided “as is” under the included open-source license. This notice does not change your license rights or rights that cannot be waived by law. License: https://github.com/thesiclab/trailcam/blob/main/LICENSE Full notice: https://github.com/thesiclab/trailcam#beta-software '
cat >"$root/bun" <<'FAKE'
#!/bin/bash
set -eu
case "$*" in
  --version) echo 1.4.5 ;;
  -e*) exit "${OLD_BUN:-0}" ;;
  'add -g @thesiclab/trailcam') echo bun-install >>"$LOG"; [[ ${FAIL_ADD:-0} == 0 ]] || exit 23; /bin/cp "$FIX/cli" "$GLOBAL_BIN/trailcam" ;;
  'remove -g @thesiclab/trailcam')
    echo bun-remove >>"$LOG"
    /bin/rm -rf -- "${BUN_INSTALL_GLOBAL_DIR:-${BUN_INSTALL:-$HOME/.bun}/install/global}/node_modules/@thesiclab/trailcam" ;;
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
  'prefix --global') printf '%s\n' "$NPM_PREFIX" ;;
  'uninstall --global --prefix '*)
    [[ $# == 5 && $4 == "$NPM_PREFIX" && $5 == @thesiclab/trailcam ]] || exit 88
    echo npm-remove >>"$LOG"
    [[ ${FAIL_REMOVE:-0} == 0 ]] || exit 24
    /bin/rm -rf -- "$NPM_PREFIX/lib/node_modules/@thesiclab/trailcam" "$NPM_PREFIX/bin/trailcam" ;;
  *) exit 88 ;;
esac
FAKE
cat >"$root/cli" <<'FAKE'
#!/bin/bash
if [[ $* == 'item17 offer' ]]; then
  [[ -t 0 && -t 1 ]] || exit 89
  echo offer >>"$LOG"
  exit "${FAIL_OFFER:-0}"
fi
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
  export NPM_PREFIX=${GLOBAL_BIN%/bin}
  unset BUN_INSTALL_GLOBAL_DIR
  local tools="$dir/tools" out="$dir/output" unsafe='' target_dir="${GLOBAL_BIN%/bin}/lib/node_modules/@thesiclab/trailcam/dist"
  local other_copy='' remove_hint path=$tools
  mkdir -p "$tools" "$GLOBAL_BIN" "$HOME" "$TMPDIR"
  : >"$LOG"
  for cmd in bash cat unzip rm mktemp stat readlink id; do ln -s "$(type -P "$cmd")" "$tools/$cmd"; done
  for cmd in curl uname npm; do ln -s "$FIX/$cmd" "$tools/$cmd"; done
  case $name in present|npm*|other-npm-*|broken|old|item17-failed|unsafe-bin|unsafe-parent|upg-bin) ln -s "$FIX/bun" "$tools/bun" ;; esac
  local -a args=(--yes)
  case $name in
    other-npm-*)
      NPM_PREFIX="$dir/npm global"
      other_copy=$NPM_PREFIX/lib/node_modules/@thesiclab/trailcam
      printf -v remove_hint 'npm uninstall --global --prefix %q @thesiclab/trailcam' "$NPM_PREFIX"
      mkdir -p "$other_copy" "$NPM_PREFIX/bin"
      ln -s "$FIX/cli" "$NPM_PREFIX/bin/trailcam"
      path="$tools:$NPM_PREFIX/bin:$GLOBAL_BIN" ;;
    npm-other-bun|npm-stale|bootstrap-npm)
      if [[ $name == npm-other-bun ]]; then
        export BUN_INSTALL_GLOBAL_DIR="$HOME/custom bun globals"
      fi
      other_copy=${BUN_INSTALL_GLOBAL_DIR:-$BUN_INSTALL/install/global}/node_modules/@thesiclab/trailcam
      remove_hint='bun remove -g @thesiclab/trailcam'
      mkdir -p "$other_copy" ;;
  esac
  case $name in
    npm-stale) args+=(--npm); export STALE_LINK=1 ;;
    npm|npm-other-bun|bootstrap-npm) args+=(--npm) ;;
    unsupported) export OS=Plan9 ;; arch) export ARCH=s390x ;; confirm-arm) export ARCH=aarch64 ;;
    npm-unsafe-target-dir) args+=(--npm); mkdir -p "$target_dir"; unsafe=$target_dir ;;
    npm-unsafe-target) args+=(--npm); mkdir -p "$target_dir"; unsafe=$target_dir/cli.js; : >"$unsafe" ;;
    unsafe-bin) unsafe=$GLOBAL_BIN ;;
    unsafe-parent) unsafe=${GLOBAL_BIN%/bin} ;;
    unsafe-tmp) unsafe=$TMPDIR ;;
    upg-bin) chmod 0775 "$GLOBAL_BIN" ;;
    sticky-tmp) chmod 1777 "$TMPDIR" ;;
    item17-failed) export FAIL_OFFER=1 ;;
    other-npm-failed) export FAIL_REMOVE=1 ;;
    broken) export FAIL_ADD=1 ;; failed-download) export FAIL_FETCH=22 ;; old) export OLD_BUN=1 ;;
  esac
  if [[ -n $unsafe ]]; then chmod 0777 "$unsafe"; fi
  case $name in
    decline|confirm|confirm-arm|other-npm-kept|item17-failed)
      local -a replies=(n)
      case $name in confirm|confirm-arm|item17-failed) replies=(y) ;; other-npm-kept) replies=(y n) ;; esac
      # Installer text comes from stdin, but only the PTY can answer the question.
      # shellcheck disable=SC2016 # The PTY's shell expands INSTALLER.
      printf '%s\n' "${replies[@]}" | env PATH="$path" SHELL=/bin/bash /usr/bin/script -qec 'bash -s <"$INSTALLER"' /dev/null >"$out" 2>&1 || status=$? ;;
    unattended) printf 'y\n' | env PATH="$tools" /usr/bin/setsid --wait bash "$INSTALLER" >"$out" 2>&1 || status=$? ;;
    *) env PATH="$path" bash -s -- "${args[@]}" <"$INSTALLER" >"$out" 2>&1 || status=$? ;;
  esac
  # The beta notice shows once, before the plan and the question, on stderr only.
  case $name in unsupported|arch) ;; *)
    local text; text=$(tr -d '\r' <"$out" | tr '\n' ' ')
    if [[ $text != *"$notice"*'Install plan'* || ${text%%"$notice"*} == *'Install plan'* || ${text#*"$notice"} == *'Beta software.'* ]]; then
      cat "$out" >&2; printf 'FAIL %s: no beta notice before the plan\n' "$name" >&2; exit 1
    fi ;;
  esac
  if [[ $name == unattended ]] && PATH="$tools" /usr/bin/setsid --wait bash "$INSTALLER" 2>/dev/null | grep -Fq 'Beta software.'; then
    printf 'FAIL %s: beta notice on stdout\n' "$name" >&2; exit 1
  fi
  local actual; actual=$(paste -sd, "$LOG")
  [[ $actual == "$expected" ]] || { cat "$out" >&2; printf 'FAIL %s: %s, expected %s\n' "$name" "$actual" "$expected" >&2; exit 1; }
  if [[ $expected == *version || $expected == *,offer ]]; then
    if [[ $status != 0 ]] || ! grep -Fq 'Trailcam test version' "$out"; then cat "$out" >&2; exit 1; fi
    [[ $(tail -n 1 "$out" | tr -d '\r') == 'Open a new terminal, then run: trailcam setup' ]] || { cat "$out" >&2; printf 'FAIL %s: no next step\n' "$name" >&2; exit 1; }
  else
    [[ $status != 0 ]] || { printf 'FAIL %s: expected failure\n' "$name" >&2; exit 1; }
  fi
  if [[ $name == item17-failed ]] && ! grep -Fq 'Item 17 setup did not finish; retry with: trailcam item17 install' "$out"; then
    cat "$out" >&2; printf 'FAIL %s: no retry instructions\n' "$name" >&2; exit 1
  fi
  if [[ -n $unsafe ]] && ! grep -Fq "Trailcam: $unsafe is writable by other users; fix its permissions" "$out"; then
    cat "$out" >&2; printf 'FAIL %s: no permission diagnostic for %s\n' "$name" "$unsafe" >&2; exit 1
  fi
  case $name in
    other-npm-*|npm-other-bun|npm-stale)
      if ! grep -Fxq "  Then offer to remove the other copy at $other_copy ($remove_hint), so only one Trailcam remains." < <(tr -d '\r' <"$out"); then
        cat "$out" >&2; printf 'FAIL %s: missing removal plan\n' "$name" >&2; exit 1
      fi ;;
    *)
      if grep -Eq 'Then offer to remove the other copy|Remove the other Trailcam copy' "$out"; then
        cat "$out" >&2; printf 'FAIL %s: unexpected removal offer\n' "$name" >&2; exit 1
      fi ;;
  esac
  case $name in
    other-npm-removed|npm-other-bun)
      if [[ -e $other_copy ]] || ! grep -Fxq 'Removed the other copy.' "$out" || grep -Fq 'Remove the other Trailcam copy' "$out"; then
        cat "$out" >&2; printf 'FAIL %s: expected unattended removal\n' "$name" >&2; exit 1
      fi ;;
    other-npm-kept)
      if [[ ! -d $other_copy ]] || ! grep -Fq "Remove the other Trailcam copy at $other_copy? [y/N] " "$out" ||
        ! grep -Fq "Kept the other copy at $other_copy. Remove it later with: $remove_hint" "$out"; then
        cat "$out" >&2; printf 'FAIL %s: expected an offer and the command to remove the kept copy\n' "$name" >&2; exit 1
      fi ;;
    other-npm-failed)
      if [[ ! -d $other_copy ]] || ! grep -Fxq "Could not remove the other copy. Run: $remove_hint" "$out"; then
        cat "$out" >&2; printf 'FAIL %s: expected the command to retry removal\n' "$name" >&2; exit 1
      fi ;;
    npm-stale|bootstrap-npm)
      if [[ ! -d $other_copy ]]; then
        cat "$out" >&2; printf 'FAIL %s: the other copy was not kept\n' "$name" >&2; exit 1
      fi ;;
  esac
  if [[ $name == other-npm-removed ]] && grep -Fq 'first on PATH.' "$out"; then
    cat "$out" >&2; printf 'FAIL %s: PATH advice did not account for removal\n' "$name" >&2; exit 1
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
  exit 0
fi
run_case present bun-install,version
run_case item17-failed bun-install,version,offer
run_case npm npm-install,version
run_case npm-stale npm-install
run_case other-npm-removed bun-install,npm-remove,version
run_case other-npm-kept bun-install,version,offer
run_case other-npm-failed bun-install,npm-remove,version
run_case npm-other-bun npm-install,bun-remove,version
run_case bootstrap-npm download,bootstrap,npm-install,version
run_case bootstrap download,bootstrap,bun-install,version
run_case confirm download,bootstrap,bun-install,version,offer
# Item 17 installs only on x86-64; other Linux machines get no offer.
run_case confirm-arm download,bootstrap,bun-install,version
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
