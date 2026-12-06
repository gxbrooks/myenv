#!/bin/bash
#
# Assert tmux (terminal multiplexer) — install and verify. Idempotent and
# safe to run multiple times.
#
# Needed so a long-running terminal session (e.g. Claude Code over SSH)
# survives a dropped connection: run it inside `tmux new -s <name>` and
# reattach later with `tmux attach -t <name>` even after the SSH session
# that started it has ended.
#
# Installs via the system package manager (apt/dnf/pacman — detected, not
# assumed) since tmux has no official cross-distro installer script the
# way Tailscale does.
#
# Usage: assert_tmux.sh [--Debug|-d] [--Check|-c]

DEBUG=false
CHECK=false

script_name="$(basename "${BASH_SOURCE[0]}")"
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

while [[ $# -gt 0 ]]; do
    case $1 in
        --Debug|-d) DEBUG=true ;;
        --Check|-c) CHECK=true ;;
        *)
            echo "Error   : Unrecognized argument $1 in $script_name." >&2
            echo "Usage   : $script_name [--Debug|-d] [--Check|-c]" >&2
            exit 1
            ;;
    esac
    shift
done

$DEBUG && echo "Debug   : Starting: $script_name"
$DEBUG && echo "Debug   : script_dir = $script_dir"

is_tmux_installed() {
    command -v tmux >/dev/null 2>&1
}

package_manager() {
    if command -v apt-get >/dev/null 2>&1; then
        echo "apt"
    elif command -v dnf >/dev/null 2>&1; then
        echo "dnf"
    elif command -v yum >/dev/null 2>&1; then
        echo "yum"
    elif command -v pacman >/dev/null 2>&1; then
        echo "pacman"
    elif command -v zypper >/dev/null 2>&1; then
        echo "zypper"
    else
        echo ""
    fi
}

install_tmux() {
    if is_tmux_installed; then
        $DEBUG && echo "Debug   : tmux already installed ($(tmux -V 2>/dev/null))"
        return 0
    fi

    local pm
    pm="$(package_manager)"
    if [[ -z "$pm" ]]; then
        echo "Error   : No supported package manager found (apt/dnf/yum/pacman/zypper)." >&2
        echo "Error   : Install tmux manually, then re-run this script to verify." >&2
        return 1
    fi

    if $CHECK; then
        echo "Check   : Would install tmux via $pm"
        return 1
    fi

    echo "Info    : Installing tmux via $pm"
    case "$pm" in
        apt)
            sudo apt-get update -qq && sudo apt-get install -y tmux
            ;;
        dnf)
            sudo dnf install -y tmux
            ;;
        yum)
            sudo yum install -y tmux
            ;;
        pacman)
            sudo pacman -Sy --noconfirm tmux
            ;;
        zypper)
            sudo zypper install -y tmux
            ;;
    esac
    local install_rc=$?

    if [[ $install_rc -ne 0 ]]; then
        echo "Error   : tmux install via $pm failed (exit $install_rc)" >&2
        return 1
    fi

    if ! is_tmux_installed; then
        echo "Error   : Package manager reported success but the tmux command was not found" >&2
        return 1
    fi

    echo "Result  : tmux installed ($(tmux -V 2>/dev/null))"
    return 0
}

verify_tmux() {
    if $CHECK; then
        echo "Check   : Would verify tmux -V reports a version"
        return 0
    fi

    local version
    version="$(tmux -V 2>/dev/null)"
    if [[ -z "$version" ]]; then
        echo "Error   : tmux is on PATH but 'tmux -V' returned nothing" >&2
        exit 1
    fi

    echo "Result  : tmux ready — $version"
    return 0
}

install_tmux
install_rc=$?
if [[ $install_rc -ne 0 ]] && ! $CHECK; then
    exit 1
fi

verify_tmux

if $CHECK; then
    echo "Result  : assert_tmux check complete"
else
    echo "Result  : assert_tmux finished successfully"
fi

exit 0
