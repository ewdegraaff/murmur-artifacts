#!/usr/bin/env bash
# Install the pinned mur and nexus on a Linux x86_64 runner, each checked against its published
# sha256. Move a pin deliberately: `mur build` and `mur index` decide the bytes of a release.
#
#   scripts/install-tools.sh <bin-dir>
set -euo pipefail

MUR_VERSION="0.18.0"
NEXUS_VERSION="0.8.0"
BIN="${1:?usage: $0 <bin-dir>}"
mkdir -p "$BIN"; BIN="$(cd "$BIN" && pwd)"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

gh release download "v$MUR_VERSION" --repo murmur-nexus/murmur --dir "$WORK" \
  --pattern "mur-$MUR_VERSION-linux-x86_64" --pattern checksums.txt
(cd "$WORK" && grep " mur-$MUR_VERSION-linux-x86_64\$" checksums.txt | sha256sum -c -)
install -m 0755 "$WORK/mur-$MUR_VERSION-linux-x86_64" "$BIN/mur"

TGZ="murmur-nexus-nexus-cli-$NEXUS_VERSION.tgz"
gh release download "v$NEXUS_VERSION" --repo murmur-nexus/nexus --dir "$WORK" --pattern "$TGZ" --pattern "$TGZ.sha256"
(cd "$WORK" && sha256sum -c "$TGZ.sha256")
npm install --global --prefix "$WORK/npm" "$WORK/$TGZ"
# the package, with its dependencies, stays in the prefix next to the launcher
mkdir -p "$BIN/../nexus-cli"; rm -rf "$BIN/../nexus-cli"; cp -r "$WORK/npm" "$BIN/../nexus-cli"
ln -sf "$BIN/../nexus-cli/bin/nexus" "$BIN/nexus"

"$BIN/mur" --version
"$BIN/nexus" --version
