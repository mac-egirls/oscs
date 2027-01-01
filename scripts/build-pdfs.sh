#!/usr/bin/env bash
# Compile every cheat sheet and collect the PDFs in site/public/pdfs/<course-dir>/.
# Used by both CI and dev.sh. All sheets are attempted, so one run reports every failure.
set -euo pipefail

cd "$(dirname "$0")/.."
export OUT="$PWD/site/public/pdfs"

build_one() {
  local tex="${1#./}" dir name output
  dir=$(dirname "$tex")
  name=$(basename "$tex" .tex)

  # Buffer output so parallel builds don't interleave.
  if output=$(cd "$dir" && latexmk -pdf -interaction=nonstopmode -halt-on-error -file-line-error "$name.tex" 2>&1); then
    mkdir -p "$OUT/$dir"
    cp "$dir/$name.pdf" "$OUT/$dir/"
    echo "ok      $tex"
    return
  fi

  echo "FAILED  $tex"
  if [ -n "${GITHUB_ACTIONS:-}" ]; then
    printf '::group::Log for %s\n%s\n::endgroup::\n' "$tex" "$output"
    echo "::error file=$tex::LaTeX compilation failed for $tex"
  else
    tail -n 40 <<< "$output"
  fi
  return 1
}
export -f build_one

rm -rf "$OUT"
mkdir -p "$OUT"

jobs=$(nproc 2>/dev/null || sysctl -n hw.ncpu)
find . -mindepth 2 -maxdepth 2 -name '*.tex' -not -path './template/*' -print0 \
  | xargs -0 -n 1 -P "$jobs" bash -euo pipefail -c 'build_one "$1"' _ \
  || { echo "Some cheat sheets failed to compile." >&2; exit 1; }
