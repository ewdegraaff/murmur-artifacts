# murmur-artifacts

A private [Murmur](https://murmur.nexus) artifact source for `ewdegraaff`. Not endorsed or maintained by Murmur.

| Artifact | Type | Version |
|---|---|---|
| [`preset-runtime-rust-sdlc`](artifacts/preset-runtime-rust-sdlc.md) | preset | 0.28.0 |

## Build and publish

```bash
scripts/build-preset-runtime-rust-sdlc.sh          # builds dist/, checks the sha256 in artifacts.tsv
scripts/publish.sh dist/<file>.mur.zip --dry-run   # checks everything, uploads nothing
scripts/publish.sh dist/<file>.mur.zip
```

Releases are immutable: a tag is used once.

## Install

```bash
mur config set -g registry.scopes.allow murmur,ewdegraaff
mur install -g ewdegraaff/<name>@<version>
```
