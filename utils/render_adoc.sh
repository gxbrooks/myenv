#!/bin/bash

# Render AsciiDoc to HTML and PDF with the shared house styling.
#
# Every document should look the same across projects, so the styling lives here rather
# than in each repository: the HTML gets the shared docinfo CSS, the PDF gets the
# matching asciidoctor-pdf theme, and both get asciidoctor-diagram so that embedded
# [graphviz] blocks render.
#
# Styling is resolved per document, most specific first:
#   1. --Theme / --Docinfo on the command line
#   2. <repo root>/docs/asciidoctor/{pdf-theme.yml,docinfo/} when the repository carries
#      its own house style
#   3. myenv's defaults in assets/asciidoctor/
#
# A document may still carry its own :docinfo:/:docinfodir: attributes; those win, and
# this script only supplies the shared defaults where the document sets none.
#
# Prerequisite: assert/assert_asciidoctor.sh (installs ruby, the gems and graphviz).
#
# Usage: render_adoc.sh [--Format|-f html|pdf|all] [--Out|-o DIR]
#                       [--Theme|-t FILE] [--Docinfo DIR] [--Debug|-d] FILE.adoc...

set -uo pipefail

DEBUG=false
FORMAT=all
OUT_DIR=""
THEME_OVERRIDE=""
DOCINFO_OVERRIDE=""
FILES=()

script_name="$(basename "${BASH_SOURCE[0]}")"
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root_dir="$(cd "$script_dir/.." && pwd)"

usage() {
    echo "Usage   : $script_name [--Format|-f html|pdf|all] [--Out|-o DIR]" >&2
    echo "          [--Theme|-t FILE] [--Docinfo DIR] [--Debug|-d] FILE.adoc..." >&2
}

while [[ $# -gt 0 ]]; do
    case $1 in
        --Debug|-d) DEBUG=true ;;
        --Format|-f) shift; FORMAT=$1 ;;
        --Out|-o) shift; OUT_DIR=$1 ;;
        --Theme|-t) shift; THEME_OVERRIDE=$1 ;;
        --Docinfo) shift; DOCINFO_OVERRIDE=$1 ;;
        --help|-h) usage; exit 0 ;;
        -*)
            echo "Error   : Unrecognized argument $1 in $script_name." >&2
            usage
            exit 1
            ;;
        *) FILES+=("$1") ;;
    esac
    shift
done

if [[ ${#FILES[@]} -eq 0 ]]; then
    echo "Error   : No .adoc files given." >&2
    usage
    exit 1
fi

case "$FORMAT" in
    html|pdf|all) ;;
    *) echo "Error   : --Format must be html, pdf or all (got '$FORMAT')." >&2; exit 1 ;;
esac

# --user-install binstubs are not always on PATH; add them rather than require a login shell.
if command -v ruby >/dev/null 2>&1; then
    GEM_BIN="$(ruby -e 'require "rubygems"; print Gem.user_dir' 2>/dev/null)/bin"
    [[ -d "$GEM_BIN" ]] && PATH="$GEM_BIN:$PATH"
fi

runnable() { command -v "$1" >/dev/null 2>&1 && "$1" --version >/dev/null 2>&1; }
for cmd in asciidoctor asciidoctor-pdf; do
    if ! runnable "$cmd"; then
        echo "Error   : $cmd is not available. Run $root_dir/assert/assert_asciidoctor.sh first." >&2
        exit 1
    fi
done

DEFAULT_THEME="$root_dir/assets/asciidoctor/pdf-theme.yml"
DEFAULT_DOCINFO="$root_dir/assets/asciidoctor/docinfo"

# A repository may override the house style wholesale by carrying docs/asciidoctor/.
repo_style_dir() {
    local from=$1 top
    top="$(git -C "$from" rev-parse --show-toplevel 2>/dev/null)" || return 1
    [[ -d "$top/docs/asciidoctor" ]] && printf '%s' "$top/docs/asciidoctor"
}

status=0
for file in "${FILES[@]}"; do
    if [[ ! -f "$file" ]]; then
        echo "Error   : $file not found" >&2
        status=1
        continue
    fi
    src_dir="$(cd "$(dirname "$file")" && pwd)"
    dest="${OUT_DIR:-$src_dir}"
    mkdir -p "$dest"

    style_dir="$(repo_style_dir "$src_dir")"
    theme="$DEFAULT_THEME"
    docinfo="$DEFAULT_DOCINFO"
    [[ -n "$style_dir" && -f "$style_dir/pdf-theme.yml" ]] && theme="$style_dir/pdf-theme.yml"
    [[ -n "$style_dir" && -d "$style_dir/docinfo" ]] && docinfo="$style_dir/docinfo"
    [[ -n "$THEME_OVERRIDE" ]] && theme="$THEME_OVERRIDE"
    [[ -n "$DOCINFO_OVERRIDE" ]] && docinfo="$DOCINFO_OVERRIDE"
    $DEBUG && echo "Debug   : theme=$theme docinfo=$docinfo"

    # The document's own docinfodir wins; supply the shared one only when it sets none.
    common=(-r asciidoctor-diagram --base-dir "$src_dir" --destination-dir "$dest" --failure-level WARN)
    if ! grep -q '^:docinfodir:' "$file"; then
        common+=(-a "docinfo=shared" -a "docinfodir=$docinfo")
    fi
    $DEBUG && common+=(--verbose)

    if [[ "$FORMAT" == "html" || "$FORMAT" == "all" ]]; then
        echo "Info    : HTML  $file"
        asciidoctor "${common[@]}" "$file" || status=1
    fi
    if [[ "$FORMAT" == "pdf" || "$FORMAT" == "all" ]]; then
        echo "Info    : PDF   $file"
        asciidoctor-pdf "${common[@]}" \
            -a "pdf-theme=$theme" \
            -a "pdf-themesdir=$(dirname "$theme")" \
            "$file" || status=1
    fi
done

[[ $status -eq 0 ]] && echo "Result  : rendered ${#FILES[@]} document(s)"
exit $status
