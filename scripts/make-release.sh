#!/usr/bin/env bash
# Build everything a release adds, and write the index. Uploads nothing.
#
#   scripts/make-release.sh <tag> --out <dir> [--repo <owner>/<repo>] [--previous <index.json>]
#
# A release tag, v0.1.0, v0.2.0, ..., is only the trigger. It has no relation to the version of
# any artifact in it. A release adds every artifact version that artifacts.tsv lists and the index
# of the latest release does not. For each of those it runs scripts/build-<name>.sh, holds the
# file to the sha256 in artifacts.tsv, and writes <dir>/artifacts-index.json with `mur index
# --merge`, so the index lists every version published so far (`mur install` reads the index on the
# latest release only).
#
# Checks, each a refusal:
#   - the tag is v<major>.<minor>.0: a minor bump, never a patch;
#   - no version in artifacts.tsv has a sha256 other than the one the latest index lists;
#   - at least one version is new;
#   - a preset passes `nexus transit preset needs`;
#   - the new index lists no earlier name@version with another sha256 (the bytes gate).
#
# --previous <file> uses that index as the latest release's, for a test. Without it the index is
# downloaded from the latest release of --repo (no release means a first release).
# The repo defaults to $GITHUB_REPOSITORY, else ewdegraaff/murmur-artifacts.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
die() { echo "release: $*" >&2; exit 1; }
usage() { echo "usage: $0 <tag> --out <dir> [--repo <owner>/<repo>] [--previous <index.json>]" >&2; exit 2; }

TAG=""; OUT=""; REPO="${GITHUB_REPOSITORY:-ewdegraaff/murmur-artifacts}"; PREV=""
while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT="${2:-}"; shift 2 ;;
    --repo) REPO="${2:-}"; shift 2 ;;
    --previous) PREV="${2:-}"; shift 2 ;;
    -*) usage ;;
    *) [ -z "$TAG" ] || usage; TAG="$1"; shift ;;
  esac
done
[ -n "$TAG" ] && [ -n "$OUT" ] && [ -n "$REPO" ] || usage
for tool in mur jq unzip sha256sum; do command -v "$tool" >/dev/null || die "$tool is not installed"; done

[[ "$TAG" =~ ^v[0-9]+\.[0-9]+\.0$ ]] || die "tag $TAG is not v<major>.<minor>.0; releases bump the minor version only"

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
if [ -z "$PREV" ]; then
  if gh release download --repo "$REPO" --pattern artifacts-index.json --dir "$WORK/prev" >/dev/null 2>&1; then
    PREV="$WORK/prev/artifacts-index.json"
  fi
fi
if [ -n "$PREV" ]; then
  [ -f "$PREV" ] || die "no such index: $PREV"
  echo "release: the latest release lists:"
  jq -r '.artifacts[] | "  \(.scope)/\(.name) \(.version)" , (.name as $n | .previous_versions[]? | "  \(.scope // "")/\($n) \(.version)")' "$PREV"
else
  echo "release: no earlier release, this is the first"
fi

# name@version -> sha256 the latest index lists
listed() { [ -n "$PREV" ] && jq -r '.artifacts[] | . as $e | ($e, ($e.previous_versions[]?)) | "\($e.name)@\(.version)\t\(.sha256)"' "$PREV" || true; }
LISTED="$(listed)"

mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"
[ -z "$(ls -A "$OUT")" ] || die "$OUT is not empty"
new=0
while IFS=$'\t' read -r name version sha _; do
  [ -n "$name" ] || continue
  key="$name@$version"
  have="$(printf '%s\n' "$LISTED" | awk -F'\t' -v k="$key" '$1==k {print $2}')"
  if [ -n "$have" ]; then
    [ "$have" = "$sha" ] || die "bytes gate: $key is published with sha256 $have, artifacts.tsv now says $sha; bump the version"
    continue
  fi
  echo "release: new $key"
  build="$HERE/scripts/build-$name.sh"
  [ -x "$build" ] || die "no build script for $name (expected scripts/build-$name.sh)"
  mkdir "$WORK/b-$name"
  "$build" --out "$WORK/b-$name"
  cp "$WORK/b-$name/$name-$version.mur.zip" "$OUT/" || die "$name did not build $name-$version.mur.zip"
  [ "$(sha256sum "$OUT/$name-$version.mur.zip" | cut -d' ' -f1)" = "$sha" ] || die "$key does not match artifacts.tsv"
  runtime="$(unzip -p "$OUT/$name-$version.mur.zip" murmur.yaml | sed -n 's/^runtime:[[:space:]]*//p' | head -1)"
  if [ "$runtime" = "preset" ]; then
    command -v nexus >/dev/null || die "nexus is not installed; a preset is checked with it"
    nexus transit preset needs "$OUT/$name-$version.mur.zip" --json >/dev/null || die "nexus refuses $key"
  fi
  new=$((new + 1))
done < "$HERE/artifacts.tsv"
[ "$new" -gt 0 ] || die "$TAG adds no artifact version: artifacts.tsv lists nothing the latest release lacks. Bump a version and add its row"

merge=(); [ -z "$PREV" ] || merge=(--merge "$PREV")
mur index "$OUT" --repo "$REPO" --release "$TAG" "${merge[@]}" -o "$OUT/artifacts-index.json"

# bytes gate on the new index
if [ -n "$PREV" ]; then
  now="$(jq -r '.artifacts[] | . as $e | ($e, ($e.previous_versions[]?)) | "\($e.name)@\(.version)\t\(.sha256)"' "$OUT/artifacts-index.json")"
  while IFS=$'\t' read -r key sha; do
    [ -n "$key" ] || continue
    was="$(printf '%s\n' "$now" | awk -F'\t' -v k="$key" '$1==k {print $2}')"
    [ -z "$was" ] || [ "$was" = "$sha" ] || die "bytes gate: $key changed its sha256 in the new index"
  done <<< "$LISTED"
fi
echo "release: $TAG adds $new version(s). The index lists:"
jq -r '.artifacts[] | "  \(.scope)/\(.name) \(.version) (\(.kind)), \(.previous_versions|length) earlier"' "$OUT/artifacts-index.json"
ls -l "$OUT"
