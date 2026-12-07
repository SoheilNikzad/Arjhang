#!/bin/bash
set -u
export PATH="$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin"
export GH_PROMPT_DISABLED=1
root="$HOME/worldcraft"
exec 9>"$root/sync.lock"
flock -n 9 || exit 0
bad=0
while IFS=$'\t' read -r source dest; do
  [ -n "$source" ] || continue
  parent=$(gh api "repos/$dest" --jq '.parent.full_name' 2>/dev/null) || { echo "MISSING $dest"; bad=1; continue; }
  [ "$parent" = "$source" ] || { echo "PARENT MISMATCH $dest"; bad=1; continue; }
  upstream=$(gh api "repos/$source/commits/main" --jq .sha) || { bad=1; continue; }
  current=$(gh api "repos/$dest/commits/main" --jq .sha) || { bad=1; continue; }
  if [ "$upstream" != "$current" ]; then
    # Compare current fork SHA to upstream SHA; update only if strictly fast-forward.
    status=$(gh api "repos/$source/compare/$current...$upstream" --jq .status) || { bad=1; continue; }
    if [ "$status" != ahead ]; then echo "DIVERGED $dest ($status); manual review required"; bad=1; continue; fi
    gh repo sync "$dest" --source "$source" --branch main || { bad=1; continue; }
  fi
  actual=$(gh api "repos/$dest/commits/main" --jq .sha) || { bad=1; continue; }
  if [ "$actual" = "$upstream" ]; then echo "OK $dest $actual"; else echo "CHANGED DURING SYNC $dest $actual expected $upstream"; bad=1; fi
done < "$root/repos.tsv"
echo "END $(date -Is) status=$bad"
exit "$bad"
