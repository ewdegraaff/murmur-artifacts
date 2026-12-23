#!/usr/bin/env bash
# Publish one built .mur.zip as its own release of this source, and keep every earlier version
# installable.
#
#   scripts/publish.sh <file.mur.zip> [--repo <owner>/<repo>] [--dry-run]
#
# What it does, in order. Every step before the upload changes nothing on GitHub.
#   1. Reads name and version from the file's own murmur.yaml.
#   2. Holds the file to artifacts.tsv: the sha256 must be the one written there. Add the row first,
#      and the row is the record of what was meant to be published.
#   3. For a preset, asks nexus to check the archive whole (`nexus transit preset needs`).
#   4. Refuses when the release already exists. Releases here are immutable, so a tag is used once.
#   5. Downloads the latest release's artifacts-index.json, writes the new index with
#      `mur index --merge`, and holds it to the bytes gate: a name@version that is in both indexes
#      must carry the same sha256.
#   6. With --dry-run, stops here and says what it would upload.
#   7. Creates a draft release with the file and the index, publishes it as the latest release, and
#      verifies its attestation. A release made as a draft and then published is what makes it
#      immutable.
#
# The tag is <name>-v<version>, the form MAP reads a version from. `mur install` reads the index on
# the latest release, which is why each index carries every earlier version forward.
#
# Needs: gh (signed in), mur, jq, unzip; nexus for a preset.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO="ewdegraaff/murmur-artifacts"
DRY=0
ZIP=""

usage() { echo "usage: $0 <file.mur.zip> [--repo <owner>/<repo>] [--dry-run]" >&2; exit 2; }
die() { echo "publish: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --repo) REPO="${2:-}"; [ -n "$REPO" ] || usage; shift 2 ;;
    --dry-run) DRY=1; shift ;;
    -h|--help) usage ;;
    -*) usage ;;
    *) [ -z "$ZIP" ] || usage; ZIP="$1"; shift ;;
  esac
done
[ -n "$ZIP" ] || usage
[ -f "$ZIP" ] || die "no such file: $ZIP"
for tool in gh mur jq unzip; do command -v "$tool" >/dev/null || die "$tool is not installed"; done

# 1. identity, from the file
manifest="$(unzip -p "$ZIP" murmur.yaml)" || die "no murmur.yaml at the root of $ZIP"
field() { printf '%s\n' "$manifest" | sed -n "s/^$1:[[:space:]]*//p" | head -1 | sed 's/^"\(.*\)"$/\1/; s/^'"'"'\(.*\)'"'"'$/\1/'; }
NAME="$(field name)"; VERSION="$(field version)"; RUNTIME="$(field runtime)"
[ -n "$NAME" ] && [ -n "$VERSION" ] || die "murmur.yaml has no name or version"
[ "$(basename "$ZIP")" = "$NAME-$VERSION.mur.zip" ] || die "the file is named $(basename "$ZIP"), its manifest says $NAME-$VERSION"
TAG="$NAME-v$VERSION"
SHA="$(sha256sum "$ZIP" | cut -d' ' -f1)"
echo "publish: $NAME $VERSION ($RUNTIME), sha256 $SHA"
echo "publish: release $TAG on $REPO"

# 2. the record
row="$(awk -F'\t' -v n="$NAME" -v v="$VERSION" '$1==n && $2==v {print $3}' "$HERE/artifacts.tsv")"
[ -n "$row" ] || die "artifacts.tsv has no row for $NAME $VERSION; add it first"
[ "$row" = "$SHA" ] || die "artifacts.tsv says $row for $NAME $VERSION, this file is $SHA"

# 3. the archive, checked whole
if [ "$RUNTIME" = "preset" ]; then
  command -v nexus >/dev/null || die "nexus is not installed; a preset is checked with it"
  nexus transit preset needs "$ZIP" --json >/dev/null || die "nexus refuses the archive"
  echo "publish: nexus accepts the archive"
fi

# 4. a tag is used once
if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then die "release $TAG already exists on $REPO"; fi

# 5. the index, with every earlier version carried forward
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/release" "$WORK/previous"
cp "$ZIP" "$WORK/release/"
merge=()
if gh release download --repo "$REPO" --pattern artifacts-index.json --dir "$WORK/previous" >/dev/null 2>&1; then
  merge=(--merge "$WORK/previous/artifacts-index.json")
  echo "publish: carrying forward the versions of the latest release"
else
  echo "publish: no earlier release, this is the first index"
fi
mur index "$WORK/release" --repo "$REPO" --release "$TAG" "${merge[@]}" -o "$WORK/release/artifacts-index.json"

if [ ${#merge[@]} -gt 0 ]; then
  flat='[.artifacts[] | ({scope,name,version,sha256}, (.previous_versions[]? | {scope:.scope,name:.name,version,sha256})) ]'
  changed="$(jq -rn --slurpfile a "$WORK/previous/artifacts-index.json" --slurpfile b "$WORK/release/artifacts-index.json" '
    def rows(i): [ i.artifacts[] | . as $e | ({n:$e.name,v:$e.version,s:$e.sha256}), ($e.previous_versions[]? | {n:$e.name,v:.version,s:.sha256}) ];
    (rows($a[0]) | map({key:"\(.n)@\(.v)",value:.s}) | from_entries) as $old
    | rows($b[0]) | map(select($old[ "\(.n)@\(.v)" ] != null and $old[ "\(.n)@\(.v)" ] != .s) | "\(.n)@\(.v)") | .[]')"
  [ -z "$changed" ] || die "bytes gate: these versions changed their file under the same version: $changed"
  echo "publish: bytes gate passed"
fi

# 6.
echo "publish: the index lists:"
jq -r '.artifacts[] | "  \(.scope)/\(.name) \(.version) (\(.kind)), \(.previous_versions|length) earlier"' "$WORK/release/artifacts-index.json"
if [ "$DRY" = 1 ]; then echo "publish: dry run, nothing uploaded"; exit 0; fi

# 7. draft, then publish: that order makes the release immutable
gh release create "$TAG" --repo "$REPO" --draft --target main --title "$NAME $VERSION" \
  --notes "$NAME $VERSION. sha256 $SHA. See artifacts/$NAME.md for where the file comes from." \
  "$WORK/release/$NAME-$VERSION.mur.zip" "$WORK/release/artifacts-index.json"
gh release edit "$TAG" --repo "$REPO" --draft=false --latest
gh release view "$TAG" --repo "$REPO" --json isImmutable,tagName,url
# The attestation reaches GitHub a little after the release. An install made before it arrives warns
# W-REG-005 (no attestation), so wait for it before calling the release done.
for i in 1 2 3 4 5 6 7 8 9 10; do
  if gh release verify "$TAG" --repo "$REPO" >/dev/null 2>&1; then echo "publish: attestation verified"; exit 0; fi
  sleep 15
done
echo "publish: attestation still not verified; run: gh release verify $TAG --repo $REPO" >&2; exit 1
