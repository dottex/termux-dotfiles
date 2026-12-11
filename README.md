# termux-dotfiles

Termux-primary dotfiles, pinned binary installers, and small device utilities extracted from `todotxt` with per-path Git history preserved.

> **Scope**: Primarily for **Termux (Android)** terminal setup and bootstrapping. Personal task and time-tracking data remain in `todotxt` (synced separately).

## Contents

| Path | Purpose |
| :--- | :--- |
| `termux/.termux/termux.properties` | 2-row extra-keys layout tuned for Fish shell autosuggestions and Timewarrior |
| `scripts/termux/install-ghq.sh` | Termux-only installer for pinned, SHA-256-verified `ghq` into `~/.local/bin` |
| `scripts/termux/install-todo-sh.sh` | Termux-only installer for pinned, SHA-256-verified `todo.sh` + completion into `~/.local/bin` |
| `scripts/termux/lib.sh` | Shared Termux guard, `pkg` helper, and checksum download utilities |
| `scripts/test_termux_installers.py` | Offline unit tests for the Termux installers (uses fake `curl`) |
| `scripts/nocaps.ahk` | Windows AutoHotkey helper to remap `CapsLock` to `Control` |

## Setup

### 1. Link Termux Configuration with GNU Stow
```bash
mkdir -p ~/.termux
stow -t ~ termux
termux-reload-settings
```

### 2. Install Pinned CLI Tools (Termux Only)
```bash
bash scripts/termux/install-ghq.sh
bash scripts/termux/install-todo-sh.sh
```
Both scripts exit `1` outside Termux, skip work if the pinned version is already installed, and never touch `~/.todo`.

## Testing

```bash
python3 -m unittest discover -s scripts -p 'test_*.py'
```

## Versioning

This repository follows **Semantic Versioning (`vMAJOR.MINOR.PATCH`)** documented in [CHANGELOG.md](CHANGELOG.md):
- **PATCH**: Pinned binary version/SHA-256 bumps or bug fixes.
- **MINOR**: New keybindings, scripts, or installer capabilities.
- **MAJOR**: Breaking Stow target or layout changes.
