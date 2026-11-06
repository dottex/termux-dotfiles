#!/usr/bin/env bash
# Install todo.sh (https://github.com/todotxt/todo.txt-cli) into ~/.local/bin on Termux.
# Configuration comes from this repo: stow -t ~ todo.txt-cli (~/.todo/config).
# Usage: bash scripts/termux/install-todo-sh.sh
# Overrides: BIN_DIR, TODO_TXT_VERSION (then also set TODO_TXT_SHA256).
set -euo pipefail

# shellcheck source=scripts/termux/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

TODO_TXT_VERSION="${TODO_TXT_VERSION:-2.14.0}"
# SHA-256 of todo.txt_cli-2.14.0.tar.gz
TODO_TXT_SHA256="${TODO_TXT_SHA256:-71a703ecbf79a163f1aa9b831e7ea0e6036cdbb06fdfc6b5c3502b627efb873d}"

require_termux

if [ -x "$BIN_DIR/todo.sh" ] && grep -q "^VERSION=\"$TODO_TXT_VERSION\"" "$BIN_DIR/todo.sh"; then
    log "todo.sh $TODO_TXT_VERSION already installed at $BIN_DIR/todo.sh"
else
    require_pkgs curl tar
    make_workdir
    asset="todo.txt_cli-${TODO_TXT_VERSION}.tar.gz"
    fetch "https://github.com/todotxt/todo.txt-cli/releases/download/v${TODO_TXT_VERSION}/${asset}" "$WORKDIR/$asset"
    verify_sha256 "$WORKDIR/$asset" "$TODO_TXT_SHA256"
    tar -xzf "$WORKDIR/$asset" -C "$WORKDIR"
    src="$WORKDIR/todo.txt_cli-${TODO_TXT_VERSION}"

    mkdir -p "$BIN_DIR"
    install -m 755 "$src/todo.sh" "$BIN_DIR/todo.sh"
    if command -v termux-fix-shebang >/dev/null 2>&1; then
        termux-fix-shebang "$BIN_DIR/todo.sh"
    fi

    completion_dir="${PREFIX:-}/share/bash-completion/completions"
    if mkdir -p "$completion_dir" 2>/dev/null; then
        install -m 644 "$src/todo_completion" "$completion_dir/todo.sh"
    fi
    log "Installed todo.sh $TODO_TXT_VERSION to $BIN_DIR/todo.sh"
fi

# Never touch ~/.todo: it is managed by Stow from this repository.
if [ ! -e "$HOME/.todo/config" ]; then
    # shellcheck disable=SC2088
    log "~/.todo/config not found. From the repo root run: stow -t ~ todo.txt-cli"
fi

ensure_path
