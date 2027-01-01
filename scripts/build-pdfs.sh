#!/usr/bin/env bash
# Compile every cheat sheet and collect the PDFs in site/public/pdfs/<course-dir>/.
# Used by both CI and dev.sh. All sheets are attempted, so one run reports every failure.
#
# Set PDF_CACHE to a directory to reuse PDFs whose committed sources haven't changed.
# --count-stale prints how many sheets need compiling, without compiling anything.
set -euo pipefail

cd "$(dirname "$0")/.."
export OUT="$PWD/site/public/pdfs"
[ -z "${PDF_CACHE:-}" ] || PDF_CACHE=$(realpath -m "$PDF_CACHE")
export PDF_CACHE="${PDF_CACHE:-}"

# A sheet depends on its course directory, the package list and this script.
cache_key() {
  git rev-parse "HEAD:$1" HEAD:tl_packages HEAD:scripts/build-pdfs.sh
}

is_cached() {
  local sheet="$PDF_CACHE/$1/$2"
  [ -n "$PDF_CACHE" ] && [ -s "$sheet.pdf" ] && [ "$(cat "$sheet.key" 2> /dev/null)" = "$(cache_key "$1")" ]
}

save_to_cache() {
  local dir=$1 name=$2
  [ -n "$PDF_CACHE" ] || return 0
  # The key only covers the course directory, so never reuse a sheet that reads outside it.
  if [ ! -f "$dir/$name.fls" ] || grep -q '^INPUT \.\./' "$dir/$name.fls"; then
    rm -f "$PDF_CACHE/$dir/$name".*
    return 0
  fi
  mkdir -p "$PDF_CACHE/$dir"
  cp "$dir/$name.pdf" "$PDF_CACHE/$dir/"
  cache_key "$dir" > "$PDF_CACHE/$dir/$name.key"
}
export -f cache_key is_cached save_to_cache

find_sheets() {
  find . -mindepth 2 -maxdepth 2 -name '*.tex' -not -path './template/*' -print0
}

build_one() {
  local tex="${1#./}" dir name output
  dir=$(dirname "$tex")
  name=$(basename "$tex" .tex)

  if is_cached "$dir" "$name"; then
    mkdir -p "$OUT/$dir"
    cp "$PDF_CACHE/$dir/$name.pdf" "$OUT/$dir/"
    echo "reused  $tex"
    return
  fi

  # Buffer output so parallel builds don't interleave.
  if output=$(cd "$dir" && latexmk -pdf -interaction=nonstopmode -halt-on-error -file-line-error "$name.tex" 2>&1); then
    mkdir -p "$OUT/$dir"
    cp "$dir/$name.pdf" "$OUT/$dir/"
    save_to_cache "$dir" "$name"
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

if [ "${1:-}" = --count-stale ]; then
  stale=0
  while IFS= read -r -d '' tex; do
    tex=${tex#./}
    is_cached "$(dirname "$tex")" "$(basename "$tex" .tex)" || stale=$((stale + 1))
  done < <(find_sheets)
  echo "$stale"
  exit
fi

rm -rf "$OUT"
mkdir -p "$OUT"

jobs=$(nproc 2>/dev/null || sysctl -n hw.ncpu)
find_sheets \
  | xargs -0 -n 1 -P "$jobs" bash -euo pipefail -c 'build_one "$1"' _ \
  || { echo "Some cheat sheets failed to compile." >&2; exit 1; }
