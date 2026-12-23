# preset-runtime-rust-sdlc

A Transit board that takes a unit of work on a Rust command line project from intake to merged code. One artifact of type `preset`: its rosters, capsules, scripts and templates are inside the file.

**This is a private setup. It is not endorsed or maintained by Murmur.** The preset is written in [murmur-nexus/nexus](https://github.com/murmur-nexus/nexus) and republished here under this account's scope, `ewdegraaff`.

## Where the file comes from

| | |
|---|---|
| Source | `presets/transit/preset-runtime-rust-sdlc` in murmur-nexus/nexus, tag `v0.8.0`, commit `efd20ea08f18f1be2466f320f84b8c56e05fdf34` |
| Built with | `nexus transit preset pack presets/transit/preset-runtime-rust-sdlc --out dist`, nexus 0.8.0, mur 0.18.0 |
| File | `preset-runtime-rust-sdlc-0.28.0.mur.zip`, 376,804 bytes, 223 files |
| sha256 | `adb0db0674542461c8034ab8d8ca60427af8ec2d5d682c2eeb880d8e4ceb8afa` |
| Needs | mur 0.18.0 and nexus 0.7.0, or newer |

Three separate packs from that tag gave the same hash. The file is not in git: this repo builds it from the tag above and attaches it to the release.

```bash
scripts/build-preset-runtime-rust-sdlc.sh   # clones the tag (or --nexus <clone>), packs, checks the sha256
```

## What it asks for

Run `nexus transit preset needs <file> --json` for the full list. In short:

- scripts that run on your machine (Route, Guard, Ship, Observe), and one compiled script capsule, `github`, with network access;
- a GitHub token (`GITHUB_TOKEN`), and either your Claude login (`set1-process`) or `ANTHROPIC_API_KEY` (`set2-http`);
- 30 settings asked at install, among them `allow_merge`, whose default in this package is `true`.

## Install

```bash
mur config set -g registry.scopes.allow murmur,ewdegraaff
mur install ewdegraaff/preset-runtime-rust-sdlc@0.28.0
nexus transit preset install ewdegraaff/preset-runtime-rust-sdlc@0.28.0 --project <project>
```

The second step installs what the members pin, from the scopes you allow. The form of the third line is the one the design assumes; check `nexus transit preset install --help`.
