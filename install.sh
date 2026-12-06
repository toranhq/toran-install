#!/bin/sh
# Installs the Toran binary on macOS or Linux from dl.toran.run, the pool's
# release downloads (#3429).
#
#   curl -fsSL https://toran.run/install.sh | sh
#
# It reads prompts from the terminal, so it also works piped. With Homebrew,
# or apt-get or dnf on Linux, it offers to install git and gh, which Toran
# needs. It needs curl, a SHA-256 utility, gunzip and mktemp, which come with
# the OS, and the pool's download token, which the maintainer hands out: it
# takes the one in the keychain (service toran, account release-download), or
# asks for it once without echo. The token reaches curl only as config on
# stdin, never in a URL, an argument or a file.
#
# It reads stable.json, then v<version>/toran-<platform>-<arch>.sha256 and
# .gz, installs ~/.local/bin/toran (TORAN_BIN_DIR to put it elsewhere), adds
# that directory to PATH in your shell's profile if it is not there, hands the
# token to toran setup release-download for the self-update, then runs toran
# setup in the same terminal. Running it again installs the newest release.

set -eu
TORAN_INSTALLER_RELEASE=v0.105.0

DOWNLOAD_HOST=dl.toran.run
ORIGIN=https://$DOWNLOAD_HOST
KEYCHAIN_SERVICE=toran
KEYCHAIN_ACCOUNT="release-download"
TOKEN_FIX="ask the maintainer for the pool's download token"
BIN_DIR=${TORAN_BIN_DIR:-${GAAL_BIN_DIR:-"$HOME/.local/bin"}}
[ "$BIN_DIR" = / ] || BIN_DIR=${BIN_DIR%/}

say() { printf '%s\n' "$*"; }
shell_quote() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }
die() {
  printf 'toran install: %s\n' "$*" >&2
  exit 1
}

# Answers come from the terminal on fd 3, since stdin is the script itself
# when piped into sh. TORAN_INSTALL_TTY stands in for the terminal in tests.
TTY=${TORAN_INSTALL_TTY:-${GAAL_INSTALL_TTY:-/dev/tty}}

try_tty() {
  [ -n "${tty_open:-}" ] && return 0
  # Probed in a subshell: a failed exec redirection ends a POSIX shell.
  (exec 3<"$TTY") 2>/dev/null || return 1
  exec 3<"$TTY"
  tty_open=yes
}
need_tty() {
  try_tty || die "this step needs a terminal: run the installer again in a terminal window"
}

ask() {
  need_tty
  printf '%s [y/N] ' "$1" >&2
  IFS= read -r answer <&3 || answer=""
  case "$answer" in y | Y | yes | Yes | YES) return 0 ;; *) return 1 ;; esac
}

# macOS ships a git stub that only offers the developer tools, so a tool
# counts only once it runs.
tool_available() {
  command -v "$1" >/dev/null 2>&1 && "$1" --version >/dev/null 2>&1
}
need() {
  command -v "$1" >/dev/null 2>&1 || die "$1 is needed: $2"
}
os=$(uname -s)
machine=$(uname -m)

tmp=$(mktemp -d "${TMPDIR:-/tmp}/toran-install.XXXXXX")
part=""
echo_off=""
cleanup() {
  rm -rf "$tmp"
  if [ -n "$part" ]; then rm -f "$part"; fi
  if [ -n "$echo_off" ]; then stty echo <&3 2>/dev/null || :; fi
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

# gh from GitHub's package repository: a distro's gh is often older than Toran needs.
# Called under || (set -e off), so each step returns; sudo's stdin may be this script.
install_linux_tools() {
  case "$missing" in *gh*) want_gh=yes ;; *) want_gh=no ;; esac
  case "$1" in
    apt-get)
      if [ "$want_gh" = yes ]; then
        keyring=/etc/apt/keyrings/githubcli-archive-keyring.gpg
        deb_arch=$(dpkg --print-architecture) || return 1
        curl -fsSL -o "$tmp/gh.gpg" https://cli.github.com/packages/githubcli-archive-keyring.gpg </dev/null || return 1
        sudo mkdir -p -m 755 /etc/apt/keyrings </dev/null || return 1
        sudo install -m 644 "$tmp/gh.gpg" "$keyring" </dev/null || return 1
        printf 'deb [arch=%s signed-by=%s] https://cli.github.com/packages stable main\n' "$deb_arch" "$keyring" |
          sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null || return 1
      fi
      sudo apt-get update </dev/null || return 1
      # shellcheck disable=SC2086 # $missing is a list of tool names
      sudo apt-get install -y $missing </dev/null
      ;;
    dnf)
      if [ "$want_gh" = yes ]; then
        curl -fsSL -o "$tmp/gh-cli.repo" https://cli.github.com/packages/rpm/gh-cli.repo </dev/null || return 1
        sudo install -m 644 "$tmp/gh-cli.repo" /etc/yum.repos.d/gh-cli.repo </dev/null || return 1
      fi
      # shellcheck disable=SC2086 # $missing is a list of tool names
      sudo dnf install -y $missing </dev/null
      ;;
  esac
}

missing=""
for tool in git gh; do
  if ! tool_available "$tool"; then missing="$missing $tool"; fi
done
install_hint="brew install git gh"
if [ -n "$missing" ]; then
  manager=""
  if tool_available brew; then
    manager=brew
  elif [ "$os" = Linux ] && command -v apt-get >/dev/null 2>&1; then
    manager=apt-get
    install_hint="sudo apt-get install git gh"
  elif [ "$os" = Linux ] && command -v dnf >/dev/null 2>&1; then
    manager=dnf
    install_hint="sudo dnf install git gh"
  fi
  [ -n "$manager" ] || die "git and gh are needed: install them with your package manager (Homebrew: brew install git gh), then run this again"
  if [ "$manager" = brew ]; then
    question="Install the missing prerequisites with brew install git gh?"
  else
    question="Install$missing with $manager? This uses sudo, and adds GitHub's package repository for gh."
  fi
  ask "$question" || die "git and gh are needed: run $install_hint (gh: https://github.com/cli/cli/blob/trunk/docs/install_linux.md), then this again"
  if [ "$manager" = brew ]; then
    brew install git gh || die "could not install git and gh: run brew install git gh, then this again"
  else
    install_linux_tools "$manager" || die "could not install$missing: run $install_hint, then this again"
  fi
fi
tool_available git || die "git is needed: run $install_hint, then this again"
tool_available gh || die "gh is needed: run $install_hint, then this again"
need curl "install curl, then run this again"
need gunzip "install gzip, then run this again"

case "$os:$machine" in
  Darwin:arm64) platform=darwin; arch=arm64 ;;
  Darwin:x86_64)
    if [ "$(sysctl -n sysctl.proc_translated 2>/dev/null || echo 0)" = 1 ]; then
      platform=darwin; arch=arm64
    else
      platform=darwin; arch=x64
    fi
    ;;
  Linux:x86_64) platform=linux; arch=x64 ;;
  Linux:aarch64) platform=linux; arch=arm64 ;;
  *) die "no Toran binary for $os $machine; see the README" ;;
esac
# By what is installed, not by OS: macOS has no sha256sum, and a Linux may have only shasum.
if command -v sha256sum >/dev/null 2>&1; then
  sha256() { sha256sum "$1" | cut -d ' ' -f 1; }
elif command -v shasum >/dev/null 2>&1; then
  sha256() { shasum -a 256 "$1" | cut -d ' ' -f 1; }
else
  die "sha256sum is needed: install coreutils, then run this again"
fi

# The pool's download token: the one toran setup release-download stored, else
# asked for once. The keychain's own tool prints it, so no argument holds it.
token_source=keychain
case "$platform" in
  darwin) token=$(security find-generic-password -s "$KEYCHAIN_SERVICE" -a "$KEYCHAIN_ACCOUNT" -w 2>/dev/null) || token="" ;;
  *)
    # A locked keyring with no prompt to unlock it never answers, so the lookup is bounded as toran's is.
    if command -v timeout >/dev/null 2>&1; then
      token=$(timeout 10 secret-tool lookup service "$KEYCHAIN_SERVICE" account "$KEYCHAIN_ACCOUNT" 2>/dev/null) || token=""
    else
      token=$(secret-tool lookup service "$KEYCHAIN_SERVICE" account "$KEYCHAIN_ACCOUNT" 2>/dev/null) || token=""
    fi
    ;;
esac
if [ -z "$token" ]; then
  token_source=terminal
  try_tty || die "no download token for $DOWNLOAD_HOST and no terminal to ask for it: run the installer again in a terminal window"
  printf '%s download token (not shown): ' "$DOWNLOAD_HOST" >&2
  if stty -echo <&3 2>/dev/null; then echo_off=yes; fi
  IFS= read -r token <&3 || token=""
  if [ -n "$echo_off" ]; then
    stty echo <&3 2>/dev/null || :
    echo_off=""
  fi
  printf '\n' >&2
fi
token=$(printf '%s' "$token" | tr -d ' \t\r\n')
[ -n "$token" ] || die "no download token was given: $TOKEN_FIX, then run this again"
# It is written into curl's config, so only a token's own characters may pass.
case "$token" in
  *[!A-Za-z0-9+/=_-]*) die "the download token has characters a download token never has (letters, digits, + / = _ - only): $TOKEN_FIX" ;;
esac

# GETs $ORIGIN/$1 into the file $2 and prints its HTTP status. The token goes as
# curl config on stdin; no redirect is followed, so it reaches dl.toran.run only.
fetch() {
  printf 'header = "Authorization: Bearer %s"\n' "$token" |
    curl -sS -K - -o "$2" -w '%{http_code}' "$ORIGIN/$1" 2>"$tmp/curl.err"
}
# A token from the keychain is not asked for again, so its refusal names where to replace it.
answered() {
  case "$1" in
    200) ;;
    401 | 403)
      if [ "$token_source" = keychain ]; then
        die "$DOWNLOAD_HOST refused the download token in the keychain (HTTP $1): $TOKEN_FIX, store it with toran setup release-download, then run this again"
      fi
      die "$DOWNLOAD_HOST refused the download token (HTTP $1): $TOKEN_FIX, then run this again"
      ;;
    000) die "could not reach $DOWNLOAD_HOST: $(head -n 1 "$tmp/curl.err")" ;;
    *) die "could not read $DOWNLOAD_HOST/$2 (HTTP $1)" ;;
  esac
}

code=$(fetch stable.json "$tmp/stable.json") || code=000
answered "$code" stable.json
release=$(tr -d ' \t\r\n' <"$tmp/stable.json" | sed -n 's/.*"version":"\([0-9][0-9A-Za-z.+-]*\)".*/\1/p')
[ -n "$release" ] || die "$DOWNLOAD_HOST/stable.json names no release version"
asset="toran-$platform-$arch"
sums="v$release/$asset.sha256"
code=$(fetch "$sums" "$tmp/$asset.sha256") || code=000
answered "$code" "$sums"
want=$(head -n 1 "$tmp/$asset.sha256" | cut -d ' ' -f 1)
case "$want" in
  *[!0-9a-f]* | "") want="" ;;
esac
[ "${#want}" -eq 64 ] || die "$DOWNLOAD_HOST/$sums does not start with a SHA-256"
gz="$tmp/$asset.gz"
code=$(fetch "v$release/$asset.gz" "$gz") || code=000
answered "$code" "v$release/$asset.gz"

mkdir -p "$BIN_DIR"
dest="$BIN_DIR/toran"
# Beside the destination, so the rename over it is atomic.
part="$BIN_DIR/.toran.install.$$"
gunzip -c "$gz" >"$part" || die "could not unpack $asset"
got=$(sha256 "$part")
[ "$got" = "$want" ] || die "checksum mismatch: the release says $want, the binary is $got"
chmod 755 "$part"
mv -f "$part" "$dest"
part=""

if version=$("$dest" --version 2>/dev/null); then
  say "Installed $dest: $(printf '%s\n' "$version" | head -n 1)"
else
  say "Installed $dest, but it did not run."
fi
# Files fetched with curl are not quarantined, so this only shows when
# something else marked the file; clearing it is a stopgap until Toran is
# signed with a Developer ID and notarized.
if [ "$platform" = darwin ] && command -v xattr >/dev/null 2>&1 && xattr -p com.apple.quarantine "$dest" >/dev/null 2>&1; then
  say "macOS quarantined it; clear that once with: xattr -d com.apple.quarantine \"$dest\""
fi

# PATH, once, in the login shell's profile.
case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *)
    if [ "$BIN_DIR" = "$HOME/.local/bin" ]; then
      # shellcheck disable=SC2016 # written to the profile as it is, for the shell to expand
      export_line='export PATH="$HOME/.local/bin:$PATH"'
    else
      export_line="export PATH=\"$BIN_DIR:\$PATH\""
    fi
    case "${SHELL:-}" in
      */bash) profile="$HOME/.bash_profile" ;;
      *) profile="$HOME/.zprofile" ;;
    esac
    if ! grep -qsxF "$export_line" "$profile"; then
      printf '\n# toran\n%s\n' "$export_line" >>"$profile"
      say "Added $BIN_DIR to PATH in $profile."
    fi
    ;;
esac
# An npm install of Toran moves to the binary: its services re-pointed, its package removed (#825).
"$dest" move-to-binary || say "The npm install of Toran was not fully moved: fix what is said above, then run $dest move-to-binary."
old_ifs=$IFS
reported_legacy=no
IFS=:
for dir in $PATH; do
  [ -n "$dir" ] || dir=.
  [ "$dir" = / ] || dir=${dir%/}
  candidate="$dir/gaal"
  if [ "$candidate" = "$BIN_DIR/gaal" ]; then
    if [ -x "$candidate" ] && [ "$reported_legacy" = no ]; then
      say "Kept $candidate, the earlier name of this binary: nothing removes it; remove it by hand with: rm $(shell_quote "$candidate")"
      reported_legacy=yes
    fi
  elif [ -x "$candidate" ] && [ "$candidate" != "$dest" ]; then
    if [ -d "${dir%/bin}/lib/node_modules/gaal" ]; then
      say "Another Toran is on PATH: $candidate (remove it with: npm uninstall --global --prefix ${dir%/bin} gaal)"
    else
      say "Another Toran is on PATH: $candidate (remove it with: rm $(shell_quote "$candidate"))"
    fi
  fi
done
IFS=$old_ifs
# Where the self-update reads it: the keychain, or beside the App keys in key files.
printf '%s\n' "$token" | "$dest" setup release-download ||
  say "The download token was not stored, so this binary cannot update itself: fix what is said above, then run $dest setup release-download and paste it."
token=""
say "New terminals pick up PATH from the profile."
if try_tty; then
  "$dest" setup <&3
else
  "$dest" setup </dev/null
fi
