#!/bin/sh
# Installs the Blood compiler this engine is written for on a throwaway runner. The installer checks the download
# against the release's own checksums.
set -eu
dir=$(mktemp -d)
curl -fsSL -o "$dir/install.sh" https://github.com/anomalyco/blood/raw/HEAD/tools/install/install.sh
sh "$dir/install.sh" --version "${BLOOD_VERSION:?}"
echo "$HOME/.blood/bin" >> "$GITHUB_PATH"
"$HOME/.blood/bin/blood" --version
