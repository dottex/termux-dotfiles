# shellcheck shell=bash
# Shared helpers for the Termux-only installers in scripts/termux/.
# Source this file; do not execute it.

BIN_DIR="${BIN_DIR:-$HOME/.local/bin}"

log() { printf '==> %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

# Refuse to run anywhere but Termux.
require_termux() {
    if [ -z "${TERMUX_VERSION:-}" ] && [[ "${PREFIX:-}" != *com.termux* ]]; then
        die "Termux only: this installer targets Termux (TERMUX_VERSION unset, PREFIX='${PREFIX:-}')"
    fi
}

# Install missing commands with pkg. Arguments are command names that match
# their Termux package names (curl, unzip, tar).
require_pkgs() {
    local missing=() cmd
    for cmd in "$@"; do
        command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
    done
    if [ "${#missing[@]}" -gt 0 ]; then
        log "Installing missing packages: ${missing[*]}"
        pkg install -y "${missing[@]}"
    fi
}

# Temporary work directory, removed on exit.
make_workdir() {
    WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/termux-install.XXXXXX")"
    # shellcheck disable=SC2064
    trap "rm -rf '$WORKDIR'" EXIT
}

# fetch URL DEST
fetch() {
    log "Downloading $1"
    curl -fsSL --retry 3 -o "$2" "$1"
}

# verify_sha256 FILE EXPECTED
verify_sha256() {
    local actual
    actual="$(sha256sum "$1" | cut -d' ' -f1)"
    [ "$actual" = "$2" ] || die "checksum mismatch for $(basename "$1"): expected $2, got $actual"
}

# Make sure BIN_DIR is on PATH; offer to add it for fish or bash.
ensure_path() {
    case ":$PATH:" in
        *":$BIN_DIR:"*) return 0 ;;
    esac
    log "$BIN_DIR is not on PATH"
    local line target
    if [ "$(basename "${SHELL:-}")" = fish ] || command -v fish >/dev/null 2>&1; then
        target="fish (fish_add_path)"
        line="fish_add_path $BIN_DIR"
    else
        target="$HOME/.bashrc"
        line="export PATH=\"$BIN_DIR:\$PATH\""
    fi
    if [ -t 0 ]; then
        local answer
        read -r -p "Add it via $target? [y/N] " answer
        if [[ "$answer" =~ ^[Yy] ]]; then
            if [[ "$target" == fish* ]]; then
                fish -c "$line"
            else
                printf '\n%s\n' "$line" >> "$HOME/.bashrc"
            fi
            log "Added. Open a new shell to pick it up."
            return 0
        fi
    fi
    log "Add it yourself with: $line"
}
