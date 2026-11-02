#!/usr/bin/env bash
# Install ghq (https://github.com/x-motemen/ghq) into ~/.local/bin on Termux.
# Usage: bash scripts/termux/install-ghq.sh
# Overrides: BIN_DIR, GHQ_VERSION (then also set GHQ_SHA256).
set -euo pipefail

# shellcheck source=scripts/termux/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

GHQ_VERSION="${GHQ_VERSION:-1.11.2}"

require_termux

case "$(uname -m)" in
    aarch64 | arm64) arch=arm64 ;;
    x86_64) arch=amd64 ;;
    *) die "unsupported architecture $(uname -m): ghq publishes linux arm64/amd64 only" ;;
esac

# SHA-256 of the v1.11.2 release zips (cross-checked against the release SHASUMS).
case "$arch" in
    arm64) pinned_sha=0a083c5d5b214dd0f4f693cf8839b15f6b5cc4e2d91b0cb4abb8748dcdb353c9 ;;
    amd64) pinned_sha=efa5c1de4e763565b71649229449d8123ceb7131a8d0ed25755aaee73969cdf1 ;;
esac
GHQ_SHA256="${GHQ_SHA256:-$pinned_sha}"

if [ -x "$BIN_DIR/ghq" ] && "$BIN_DIR/ghq" --version 2>/dev/null | grep -q "version $GHQ_VERSION\b"; then
    log "ghq $GHQ_VERSION already installed at $BIN_DIR/ghq"
else
    require_pkgs curl unzip git
    make_workdir
    asset="ghq_linux_${arch}.zip"
    fetch "https://github.com/x-motemen/ghq/releases/download/v${GHQ_VERSION}/${asset}" "$WORKDIR/$asset"
    verify_sha256 "$WORKDIR/$asset" "$GHQ_SHA256"
    unzip -q "$WORKDIR/$asset" -d "$WORKDIR"
    mkdir -p "$BIN_DIR"
    install -m 755 "$WORKDIR/ghq_linux_${arch}/ghq" "$BIN_DIR/ghq"
    log "Installed $("$BIN_DIR/ghq" --version) to $BIN_DIR/ghq"
fi

# Repositories live under ~/ghq (see scripts/check-ghq-repos.sh).
if ! git config --global --get ghq.root >/dev/null; then
    git config --global ghq.root "$HOME/ghq"
    log "Set git config ghq.root=$HOME/ghq"
fi

ensure_path
