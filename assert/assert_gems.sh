#!/bin/bash
#
# Assert MyEnv — Ruby gems primitive.
#
# Ensures the gems named on the command line are installed, the way assert_packages.sh
# does for apt packages. Idempotent; only missing gems are installed. The caller decides
# which gems it needs (see assert/assert_asciidoctor.sh for the documentation toolchain).
#
# Gems install with --user-install (into the user gem directory) so that no step after
# the Ruby interpreter itself needs sudo. Gem binstubs pin the installing Ruby in their
# shebang, so a gem installed under a since-removed interpreter is reported as missing
# rather than as installed.
#
# Usage: assert_gems.sh [--Debug|-d] [--Check|-c] --Gems|-g "gem1 gem2 ..."

set -uo pipefail

DEBUG=false
CHECK=false
GEMS=()

script_name="$(basename "${BASH_SOURCE[0]}")"

while [[ $# -gt 0 ]]; do
    case $1 in
        --Debug|-d) DEBUG=true ;;
        --Check|-c) CHECK=true ;;
        --Gems|-g)
            shift
            # Read space-separated gem list
            GEMS=($1)
            ;;
        *)
            echo "Error   : Unrecognized argument $1 in $script_name." >&2
            echo "Usage   : $script_name [--Debug|-d] [--Check|-c] --Gems|-g \"gem1 gem2 ...\"" >&2
            exit 1
            ;;
    esac
    shift
done

if [[ ${#GEMS[@]} -eq 0 ]]; then
    echo "Error   : No gems specified. Use --Gems to provide a list." >&2
    echo "Usage   : $script_name [--Debug|-d] [--Check|-c] --Gems|-g \"gem1 gem2 ...\"" >&2
    exit 1
fi

if ! command -v gem >/dev/null 2>&1 || ! gem --version >/dev/null 2>&1; then
    if $CHECK; then
        echo "Check   : Would require a Ruby interpreter (ruby-full) before installing: ${GEMS[*]}"
        exit 1
    fi
    echo "Error   : No runnable 'gem' command. Install a Ruby interpreter first" \
         "(sudo apt-get install -y ruby-full)." >&2
    exit 1
fi

$DEBUG && echo "Debug   : Checking installation status for ${#GEMS[@]} gem(s)..."

TO_INSTALL=()

for g in "${GEMS[@]}"; do
    if gem list --installed --exact "$g" >/dev/null 2>&1; then
        $DEBUG && echo "Debug   : Gem '$g' is already installed."
    else
        $DEBUG && echo "Debug   : Gem '$g' is NOT installed."
        TO_INSTALL+=("$g")
    fi
done

install_gem() {
    local g=$1
    gem install --user-install --no-document "$g" && return 0
    # rouge >= 4 needs a C extension (strscan) and so ruby-dev; 3.30.0 is the last
    # pure-Ruby release and renders the same highlighting for our listings.
    [[ "$g" == "rouge" ]] && gem install --user-install --no-document -v 3.30.0 rouge
}

if [[ ${#TO_INSTALL[@]} -gt 0 ]]; then
    if $CHECK; then
        echo "Check   : ${#TO_INSTALL[@]} gem(s) would be installed: ${TO_INSTALL[*]}"
        exit 1
    fi
    echo "Info    : Installing ${#TO_INSTALL[@]} missing gem(s): ${TO_INSTALL[*]}"
    failed=()
    for g in "${TO_INSTALL[@]}"; do
        install_gem "$g" || failed+=("$g")
    done
    if [[ ${#failed[@]} -gt 0 ]]; then
        echo "Error   : Failed to install gem(s): ${failed[*]}" >&2
        exit 1
    fi
    echo "Result  : Successfully installed ${#TO_INSTALL[@]} gem(s)."
else
    echo "Result  : All ${#GEMS[@]} gem(s) already installed."
fi

# --user-install binstubs are not always on PATH; say so once rather than let a later
# "command not found" look like a failed install.
GEM_BIN="$(ruby -e 'require "rubygems"; print Gem.user_dir' 2>/dev/null)/bin"
if [[ -d "$GEM_BIN" ]] && [[ ":$PATH:" != *":$GEM_BIN:"* ]]; then
    echo "Info    : Gem executables live in $GEM_BIN, which is not on PATH."
fi
