# murmur-artifacts

A private [Murmur](https://murmur.nexus) artifact source for `ewdegraaff`. Not endorsed or maintained by Murmur.

| Artifact | Type | Version |
|---|---|---|
| [`preset-runtime-rust-sdlc`](artifacts/preset-runtime-rust-sdlc.md) | preset | 0.28.0 |

## Publish

Put the new version and its sha256 in `artifacts.tsv`, merge to `main`, then push the next minor tag. CI builds, attests and publishes whatever is new.

```bash
git tag v0.2.0 && git push origin v0.2.0
scripts/make-release.sh v0.2.0 --out /tmp/rel    # the same build, locally, to check first
```

## Install

```bash
mur config set -g registry.scopes.allow murmur,ewdegraaff
mur install -g ewdegraaff/<name>@<version>
```
