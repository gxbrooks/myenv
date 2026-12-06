#!/bin/bash
#
# Assert MyEnv — AsciiDoctor toolchain.
#
# Ensures this workstation can render .adoc documents to HTML and PDF for any project:
# asciidoctor, asciidoctor-pdf and asciidoctor-diagram, plus graphviz for the embedded
# [graphviz] blocks. The renderer that uses them is utils/render_adoc.sh.
#
# AsciiDoctor ships as Ruby gems, and the gem binstubs carry a shebang pinned to the
# Ruby that installed them (#!/usr/bin/ruby3.2). An OS upgrade that removes that
# interpreter leaves the binstubs in place but unrunnable -- "cannot execute: required
# file not found" rather than "command not found" -- so this script checks that
# asciidoctor actually runs, not merely that it is on PATH.
#
# Installation is delegated: assert_packages.sh owns the apt side (the Ruby interpreter,
# graphviz and plantuml come with the rest of the workstation package set) and
# assert_gems.sh owns the gems, which install with --user-install so that no step after
# the interpreter needs sudo. This script owns only the decision of what AsciiDoctor
# needs, and the runnable check above.
#
# Idempotent. Invoked by assert_myenv.sh or run standalone.
#
# Usage: assert_asciidoctor.sh [--Debug|-d] [--Check|-c]

set -uo pipefail

DEBUG=false
CHECK=false

PATH_ORIG="$PATH"
script_name="$(basename "${BASH_SOURCE[0]}")"
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root_dir="$(cd "$script_dir/.." && pwd)"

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

# rouge: server-side source highlighting for asciidoctor HTML and asciidoctor-pdf
# (highlight.js is client-side only and does not colorize PDF).
GEMS=(asciidoctor asciidoctor-pdf asciidoctor-diagram rouge)

# --user-install puts binstubs in the user gem bin directory, which is not on PATH in a
# non-login shell. Look there before concluding a gem is missing, or every run reinstalls.
GEM_BIN=""
if command -v ruby >/dev/null 2>&1; then
    GEM_BIN="$(ruby -e 'require "rubygems"; print Gem.user_dir' 2>/dev/null)/bin"
    [[ -d "$GEM_BIN" ]] && PATH="$GEM_BIN:$PATH"
fi

# A binstub whose interpreter is gone fails to exec; --version is the cheapest proof.
runnable() { command -v "$1" >/dev/null 2>&1 && "$1" --version >/dev/null 2>&1; }

echo ""
echo "📄 AsciiDoc / documentation toolchain..."

missing_gems=()
for cmd in asciidoctor asciidoctor-pdf; do
    runnable "$cmd" || missing_gems+=("$cmd")
done
need_ruby=false
runnable ruby || need_ruby=true
need_dot=false
command -v dot >/dev/null 2>&1 || need_dot=true

if $DEBUG; then
    echo "Debug   : ruby        $(runnable ruby && ruby --version || echo 'not runnable')"
    echo "Debug   : asciidoctor $(runnable asciidoctor && asciidoctor --version | head -1 || echo 'not runnable')"
    echo "Debug   : dot         $(command -v dot || echo 'not found')"
fi

if [[ ${#missing_gems[@]} -eq 0 ]] && ! $need_dot; then
    echo "✓ AsciiDoctor toolchain already present ($(asciidoctor --version | head -1))"
    echo "Result  : assert_asciidoctor: nothing to do"
    exit 0
fi

# Report what is wrong before changing anything: a stale binstub is a different problem
# from a missing gem, and the fix differs.
for cmd in "${missing_gems[@]}"; do
    if command -v "$cmd" >/dev/null 2>&1; then
        echo "Info    : $cmd is on PATH at $(command -v "$cmd") but will not run" \
             "(its interpreter, $(head -1 "$(command -v "$cmd")" | sed 's|^#!||'), is missing)"
    else
        echo "○ $cmd is not installed"
    fi
done
$need_dot && echo "○ graphviz (dot) is not installed; [graphviz] blocks will not render"

apt_needed=()
$need_ruby && apt_needed+=(ruby-full)
$need_dot && apt_needed+=(graphviz)

if $CHECK; then
    [[ ${#apt_needed[@]} -gt 0 ]] && echo "Check   : Would install apt package(s): ${apt_needed[*]}"
    [[ ${#missing_gems[@]} -gt 0 ]] && "$script_dir/assert_gems.sh" --Check --Gems "${GEMS[*]}"
    echo "Result  : assert_asciidoctor check complete"
    exit 0
fi

if [[ ${#apt_needed[@]} -gt 0 ]]; then
    echo "Info    : Installing apt package(s): ${apt_needed[*]}"
    if ! sudo apt-get install -y "${apt_needed[@]}"; then
        echo "Error   : Failed to install ${apt_needed[*]}" >&2
        exit 1
    fi
fi

"$script_dir/assert_gems.sh" --Gems "${GEMS[*]}" $($DEBUG && echo "--Debug") || exit 1

# The gem bin directory may only now exist; re-resolve before the final check.
if [[ -z "$GEM_BIN" ]] && command -v ruby >/dev/null 2>&1; then
    GEM_BIN="$(ruby -e 'require "rubygems"; print Gem.user_dir' 2>/dev/null)/bin"
    [[ -d "$GEM_BIN" ]] && PATH="$GEM_BIN:$PATH"
fi

if [[ -n "$GEM_BIN" ]] && [[ ":${PATH_ORIG:-}:" != *":$GEM_BIN:"* ]]; then
    echo "Info    : $root_dir/utils/render_adoc.sh adds $GEM_BIN to PATH itself, so rendering"
    echo "Info    : works without changing your shell."
fi

if runnable asciidoctor; then
    echo "✓ AsciiDoctor toolchain installed ($(asciidoctor --version | head -1))"
    echo "Result  : assert_asciidoctor: render with $root_dir/utils/render_adoc.sh"
else
    echo "Warning : gems installed but asciidoctor could not be run; check $GEM_BIN" >&2
    exit 1
fi
