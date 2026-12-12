#!/bin/bash
# Bootstrap a new Mac from two private repos: a nix-darwin flake (the machine)
# and a chezmoi source (the dotfiles).
#
#   curl -fsSL https://raw.githubusercontent.com/ivanpointer/dragos-bootstrap/main/bootstrap.sh \
#     | bash -s -- OWNER/nix-darwin-repo OWNER/chezmoi-repo OWNER/work-repo:'$HOME/path'
#
# The optional third argument is a third private repo (your working notes and
# tasks) and where to clone it, as OWNER/REPO:DESTINATION. It is cloned last,
# after the dotfiles, so the git identities and ssh config it relies on exist.
#
# This script is public and holds no secrets and no repo names. Both repos are
# private and are cloned over SSH using keys from the 1Password SSH agent, so
# the script stops once and asks you to turn that agent on.
#
# Plain /bin/bash 3.2 and absolute paths: it runs before anything is installed.
set -euo pipefail

NIX_REPO="${1:-${BOOTSTRAP_NIX_REPO:-}}"
CHEZMOI_REPO="${2:-${BOOTSTRAP_CHEZMOI_REPO:-}}"
WORK_SPEC="${3:-${BOOTSTRAP_WORK_REPO:-}}"
NIX_DIR="/etc/nix-darwin"
CHEZMOI_DIR="/etc/chezmoi"
OP_SOCK="$HOME/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
NIX_BIN="/nix/var/nix/profiles/default/bin"

info() { printf '\033[1;34m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m==> %s\033[0m\n' "$*" >&2; }
die() { printf '\033[1;31mError: %s\033[0m\n' "$*" >&2; exit 1; }

# Under `curl | bash` stdin is the script, so prompts must read the terminal.
pause() { printf '%s ' "$1"; read -r _ </dev/tty; }

[ "$(uname -s)" = "Darwin" ] || die "This is for macOS."
[ "$(uname -m)" = "arm64" ] || die "This is for Apple Silicon."
[ "$(id -u)" -ne 0 ] || die "Run as your own user, not root (it uses sudo itself)."
USAGE="Usage: bash -s -- OWNER/nix-darwin-repo OWNER/chezmoi-repo [OWNER/work-repo:DESTINATION]"
[ -n "$NIX_REPO" ] && [ -n "$CHEZMOI_REPO" ] || die "$USAGE"
WORK_REPO=""
WORK_DIR=""
if [ -n "$WORK_SPEC" ]; then
  case "$WORK_SPEC" in
    */*:/* | */*:~/*) ;;
    *) die "Third argument must be OWNER/REPO:DESTINATION (an absolute path or ~/...). $USAGE" ;;
  esac
  WORK_REPO="${WORK_SPEC%%:*}"
  WORK_DIR="${WORK_SPEC#*:}"
  case "$WORK_DIR" in "~/"*) WORK_DIR="$HOME/${WORK_DIR#\~/}" ;; esac
fi

# --- 1. Nix -----------------------------------------------------------------
if [ ! -x "$NIX_BIN/nix" ]; then
  info "Installing Determinate Nix"
  /usr/bin/curl --proto '=https' --tlsv1.2 -fsSL https://install.determinate.systems/nix |
    /bin/sh -s -- install --no-confirm
fi
[ -x "$NIX_BIN/nix" ] || die "Nix is not at $NIX_BIN/nix after install."

# --- 2. 1Password SSH agent (manual) -----------------------------------------
if [ ! -S "$OP_SOCK" ]; then
  warn "The 1Password SSH agent is not running. In the 1Password app:"
  echo "  1. Sign in."
  echo "  2. Settings -> Developer -> turn on 'Use the SSH agent'."
  echo "  3. Make sure the key for the GitHub account that owns the repos is"
  echo "     in your Personal/Private vault (the agent offers that vault until"
  echo "     chezmoi installs its agent.toml)."
  pause "Press Return when done."
  [ -S "$OP_SOCK" ] || die "Still no agent socket at: $OP_SOCK"
fi

# No ~/.ssh/config exists yet, so point ssh at the agent explicitly.
export GIT_SSH_COMMAND="/usr/bin/ssh -o IdentityAgent='$OP_SOCK' -o StrictHostKeyChecking=accept-new"
GIT="/usr/bin/git"
"$GIT" --version >/dev/null 2>&1 || {
  warn "Apple's git needs the Command Line Tools. Install them, then re-run:"
  echo "  xcode-select --install"
  exit 1
}

clone() { # clone OWNER/REPO DIR
  local repo="$1" dir="$2"
  if [ -d "$dir/.git" ]; then
    info "$dir already cloned; leaving it alone"
    return 0
  fi
  case "$dir" in
    "$HOME"/*) /bin/mkdir -p "$dir" ;;
    *)
      sudo /bin/mkdir -p "$dir"
      sudo /usr/sbin/chown "$(id -un):staff" "$dir"
      ;;
  esac
  info "Cloning $repo -> $dir"
  "$GIT" clone "git@github.com:$repo.git" "$dir" ||
    die "Clone of $repo failed. Is the right key in the 1Password agent?"
  # Versioned pre-commit hook (gitleaks); hooksPath is local config, so set it.
  [ -d "$dir/.githooks" ] && "$GIT" -C "$dir" config core.hooksPath .githooks
  return 0
}

# --- 3. The machine -----------------------------------------------------------
clone "$NIX_REPO" "$NIX_DIR"
info "Building and switching the nix-darwin flake (asks for sudo)"
"$NIX_DIR/apply.sh"

# --- 4. The dotfiles ----------------------------------------------------------
# The switch installs chezmoi and writes ~/.config/chezmoi/chezmoi.toml, which
# points at $CHEZMOI_DIR as the source directory.
clone "$CHEZMOI_REPO" "$CHEZMOI_DIR"
CHEZMOI="/run/current-system/sw/bin/chezmoi"
[ -x "$CHEZMOI" ] || die "chezmoi was not installed by the flake."
info "Applying dotfiles"
"$CHEZMOI" apply

# --- 5. The working repo --------------------------------------------------------
if [ -n "$WORK_REPO" ]; then
  clone "$WORK_REPO" "$WORK_DIR"
  # The repo's own setup, if it has one (e.g. unlocking encrypted folders with
  # a key from 1Password). Its failure is reported, never fatal: rerun it later.
  if [ -x "$WORK_DIR/script/setup" ]; then
    info "Running $WORK_DIR/script/setup"
    "$WORK_DIR/script/setup" || warn "script/setup failed; rerun it after signing in to 1Password."
  fi
fi

info "Done. Open a new terminal."
