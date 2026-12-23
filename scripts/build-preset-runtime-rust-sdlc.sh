#!/usr/bin/env bash
# Build preset-runtime-rust-sdlc from its pinned source and check it against artifacts.tsv.
#
#   scripts/build-preset-runtime-rust-sdlc.sh [--nexus <clone>] [--out <dir>]
#
# The source is presets/transit/preset-runtime-rust-sdlc in murmur-nexus/nexus at the tag below.
# With --nexus it reads that local clone, otherwise it clones the tag. Writes dist/ by default.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TAG="v0.8.0"
COMMIT="efd20ea08f18f1be2466f320f84b8c56e05fdf34"
PATH_IN_REPO="presets/transit/preset-runtime-rust-sdlc"
NAME="preset-runtime-rust-sdlc"
NEXUS=""; OUT="$HERE/dist"

while [ $# -gt 0 ]; do
  case "$1" in
    --nexus) NEXUS="${2:?}"; shift 2 ;;
    --out) OUT="${2:?}"; shift 2 ;;
    *) echo "usage: $0 [--nexus <clone>] [--out <dir>]" >&2; exit 2 ;;
  esac
done
die() { echo "build: $*" >&2; exit 1; }
command -v nexus >/dev/null || die "nexus is not installed"

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
if [ -z "$NEXUS" ]; then
  git clone --quiet --branch "$TAG" --depth 1 https://github.com/murmur-nexus/nexus.git "$WORK/clone"
  NEXUS="$WORK/clone"
fi
[ "$(git -C "$NEXUS" rev-parse "$TAG^{commit}")" = "$COMMIT" ] || die "tag $TAG in $NEXUS is not commit $COMMIT"

# Only the committed files at the tag, never the working tree.
mkdir "$WORK/src"
git -C "$NEXUS" archive "$TAG" "$PATH_IN_REPO" | tar -x -C "$WORK/src"
mkdir -p "$OUT"
nexus transit preset pack "$WORK/src/$PATH_IN_REPO" --out "$OUT"

FILE="$OUT/$NAME-$(sed -n 's/^version:[[:space:]]*//p' "$WORK/src/$PATH_IN_REPO/package.yaml" | head -1 | tr -d "\"'").mur.zip"
[ -f "$FILE" ] || FILE="$(ls "$OUT"/$NAME-*.mur.zip | head -1)"
VERSION="$(basename "$FILE" .mur.zip)"; VERSION="${VERSION#$NAME-}"
SHA="$(sha256sum "$FILE" | cut -d' ' -f1)"
WANT="$(awk -F'\t' -v n="$NAME" -v v="$VERSION" '$1==n && $2==v {print $3}' "$HERE/artifacts.tsv")"
[ -n "$WANT" ] || die "artifacts.tsv has no row for $NAME $VERSION"
[ "$WANT" = "$SHA" ] || die "built $SHA, artifacts.tsv says $WANT"
echo "build: $FILE"
echo "build: sha256 $SHA matches artifacts.tsv"
