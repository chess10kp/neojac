#!/bin/bash
# File the Rust-module failures found while implementing #90.
#
#   GH_TOKEN=ghp_… ./file.sh            file them
#   ./file.sh                           show what would be filed
#
# Any GitHub token with `issues: write` on jaseci-labs/neojac works; so does
# `gh auth login` (then GH_TOKEN may be left unset).
set -u
cd "$(dirname "$0")"
REPO="jaseci-labs/neojac"
dry=1
[ -n "${GH_TOKEN:-}" ] && dry=0
command -v gh >/dev/null && gh auth status >/dev/null 2>&1 && dry=0

for f in 0*-*.md; do
  title=$(sed -n 's/^title: "\(.*\)"$/\1/p' "$f" | head -1)
  # body is everything after the closing --- of the front matter
  body=$(awk 'BEGIN{n=0} /^---$/{n++; next} n>=2{print}' "$f")
  labels=$(sed -n 's/^labels: \(.*\)$/\1/p' "$f" | head -1)
  if [ $dry -eq 1 ]; then
    printf 'would file: %s\n  title: %s\n  labels: %s\n  body: %s lines\n\n' \
      "$f" "$title" "$labels" "$(printf '%s' "$body" | wc -l)"
    continue
  fi
  printf 'filing: %s\n' "$title"
  printf '%s\n' "$body" | gh issue create --repo "$REPO" --title "$title" --body-file - \
    ${labels:+--label "$labels"} || printf '  failed: %s\n' "$f"
done

if [ $dry -eq 1 ]; then
  cat <<'NOTE'

Nothing filed: no GitHub credential on this machine.
Either `gh auth login`, or pass a token:  GH_TOKEN=… ./file.sh
NOTE
fi
