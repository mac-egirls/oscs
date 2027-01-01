#!/usr/bin/env bash
# Make the rolling "latest" release match the given commit and files exactly.
# Usage: publish-release.sh <commit-sha> <file>...   (needs gh, GH_TOKEN and GH_REPO)
set -euo pipefail

sha=$1
shift
[ $# -gt 0 ] || { echo "No files to publish" >&2; exit 1; }

notes="Built from $sha"
if ! gh release view latest > /dev/null 2>&1; then
  gh release create latest --target "$sha" --title "Latest Build" --notes "$notes" --prerelease
fi

# Only upload files whose contents differ from what is already published.
published=$(gh release view latest --json assets --jq '.assets[] | select(.state == "uploaded") | "\(.digest) \(.name)"')
changed=()
for file in "$@"; do
  digest="sha256:$(sha256sum "$file" | cut -d' ' -f1)"
  grep -qxF "$digest $(basename "$file")" <<< "$published" || changed+=("$file")
done
echo "${#changed[@]} of $# files changed"
if [ ${#changed[@]} -gt 0 ]; then
  gh release upload latest "${changed[@]}" --clobber
fi

# Drop assets for sheets that were renamed or removed.
assets=$(gh release view latest --json assets --jq '.assets[].name')
while read -r asset; do
  for file in "$@"; do
    [ "$(basename "$file")" = "$asset" ] && continue 2
  done
  echo "Removing stale asset $asset"
  gh release delete-asset latest "$asset" --yes
done <<< "$assets"

gh release edit latest --title "Latest Build" --notes "$notes" --prerelease

# GitHub may refuse this for GITHUB_TOKEN when workflow files changed since the old tag.
# The downloads and notes are already correct, so only warn.
gh api -X PATCH "repos/$GH_REPO/git/refs/tags/latest" -f sha="$sha" -F force=true > /dev/null \
  || echo "::warning::Could not move the 'latest' tag to $sha"
