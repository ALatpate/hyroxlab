#!/usr/bin/env bash
# Puts the iPhone library on the `engine-lib` branch, under the hash of the sources it was made from.
#
#   Engine/keep.sh <folder the library was downloaded to>
#
# With nothing in the folder it looks among the last runs of the same workflow for one made from these sources, so
# that a library a Mac has already made and judged is not waited for again. Runs nothing it is given.
set -euo pipefail
key=$(git rev-parse HEAD:Engine/blood)
made="$1"; mkdir -p "$made"
if git fetch -q origin engine-lib 2>/dev/null && git cat-file -e "FETCH_HEAD:$key/libluma_engine.a" 2>/dev/null; then echo "already kept"; exit 0; fi

usable() {  # a folder holding a library, whose own notes say it is from these sources and whole
  [ -f "$1/KEY" ] && [ "$(cat "$1/KEY")" = "$key" ] && [ "$(sha256sum "$1/libluma_engine.a" | cut -d' ' -f1)" = "$(cat "$1/SHA256")" ]
}
from=""
# One library is laid straight in the folder, two each in a folder of its own.
for k in $(find "$made" -name KEY); do d=$(dirname "$k"); if usable "$d"; then from="$d"; break; fi; done
if [ -z "$from" ]; then
  for id in $(gh api "repos/$GITHUB_REPOSITORY/actions/artifacts?per_page=60" \
                -q '.artifacts[] | select((.name|startswith("phone-")) and (.expired|not)) | .id' | head -8); do
    d="$made/earlier-$id"; mkdir -p "$d"
    gh api "repos/$GITHUB_REPOSITORY/actions/artifacts/$id/zip" > "$d.zip" && unzip -qo "$d.zip" -d "$d" || continue
    if usable "$d"; then from="$d"; echo "found in an earlier run (artifact $id)"; break; fi
  done
fi
[ -n "$from" ] || { echo "::warning::no iPhone library made from $key yet"; exit 0; }

from=$(realpath "$from")
git config user.name luma-ci; git config user.email luma-ci@users.noreply.github.com
if git rev-parse -q --verify FETCH_HEAD >/dev/null && git fetch -q origin engine-lib 2>/dev/null; then
  git worktree add -q --detach lib FETCH_HEAD; cd lib
else
  git worktree add -q --detach lib; cd lib; git checkout -q --orphan engine-lib; git rm -rqf .
fi
mkdir -p "$key"; cp "$from/libluma_engine.a" "$from/SHA256" "$key/"
git add "$key"; git commit -qm "The engine from ${key:0:10}, commit ${GITHUB_SHA:0:7}"
# Two runs can keep the same library at once: the second finds it there.
git push -q origin HEAD:refs/heads/engine-lib || { git fetch -q origin engine-lib; git cat-file -e "FETCH_HEAD:$key/libluma_engine.a"; }
echo "kept $key"
