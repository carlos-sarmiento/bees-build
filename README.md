# bees-build

Build the **latest stable [Zygo/bees](https://github.com/Zygo/bees) release
tag** as a single Linux x86-64 executable. Tags containing `alpha`, `beta`, or
`rc` are excluded case-insensitively. Numeric versions sort numerically, not
lexicographically. Upstream uses Git tags for releases; its GitHub Releases list
is empty.

## Quick start

Requirements: Docker (or Podman) and network access to GitHub and the
AlmaLinux package mirrors. The build runs in the same `almalinux:10` container
CI uses.

```bash
git clone https://github.com/carlos-sarmiento/bees-build.git
cd bees-build
docker run --rm -v "$PWD:/src:Z" -w /src almalinux:10 bash -c '
  set -euo pipefail
  dnf -y --enablerepo=crb install git jq python3 gcc-c++ make libstdc++-static binutils curl tar gzip
  bash tests/version.sh
  python3 tests/upstream.py
  python3 scripts/upstream.py      # writes selection.json
  python3 tests/release-check.py
  bash scripts/build.sh            # writes dist/
  python3 tests/publish.py
'
ls dist/
```

`dist/` then holds `bees-linux-x86_64`, `SHA256SUMS`, `bees-source.tar.gz`,
`COPYING` and `BUILDINFO.txt`. Files written from inside the container are
owned by root.

`scripts/upstream.py` uses the unauthenticated GitHub API, which allows 60
requests per hour per IP address.

## How it works

- `upstream.env` names the upstream repository. `scripts/upstream.py` reads
  every upstream tags page and selects the newest stable numeric version.
- The selection records the exact commit. `scripts/build.sh` fetches that
  commit with Git, which verifies every object against the commit ID, never
  upstream main or a moving tag URL. It makes the source archive from the
  verified tree and records its SHA-256 in `BUILDINFO.txt`.
- The binary release tag mirrors upstream, such as `v0.11`. `VERSION`
  separately identifies this build wrapper using calendar versioning
  (`scripts/version.sh` validates it).
- The build uses generic x86-64 flags and embeds the C++/GCC runtimes, so the
  target needs no extra compiler runtime packages. The system glibc 2.39 or
  newer supplies libc/libm.
- The build checks the binary's help output for the selected version banner and
  for the worker, scan-mode and throttle arguments. bees has no `--version`
  switch; the version is printed with help.

## CI and releases

- `.github/workflows/ci.yml` runs the tests and a full build on pushes to
  `main`, pull requests and manual dispatch, and uploads `dist/` as a workflow
  artifact.
- `.github/workflows/release.yml` runs when a tag such as `v0.11` is pushed.
  The tag must equal the selected latest stable upstream tag. It builds from
  source and creates a GitHub release with all five files. It never overwrites
  an existing release.

## Installing a release

Download `bees-linux-x86_64` and `SHA256SUMS` from a release, verify with
`sha256sum --check --ignore-missing SHA256SUMS`, copy the binary to
`/usr/local/bin/bees` and make it executable.

## Publishing to a Forgejo or Gitea instance

`scripts/check-release.sh` and `scripts/publish.sh` implement an optional
publisher for the Forgejo/Gitea release API. They read `FORGEJO_URL`,
`FORGEJO_REPO`, and for publishing `FORGEJO_TOKEN` (a token with write access
to the repository's releases) and `FORGEJO_SHA` (the commit the release tag
points at).

- `check-release.sh` writes `publish=true` or `publish=false` to
  `$GITHUB_OUTPUT`. A complete existing release for the selected tag and exact
  upstream commit is skipped; an incomplete or retagged release fails rather
  than being overwritten.
- `publish.sh` verifies `dist/SHA256SUMS`, creates a draft release, uploads
  all five files and publishes the release only after every upload succeeds.
  The token reaches curl through a mode-0600 header file, never on the
  command line where other local users could read it.

`tests/release-check.py` and `tests/publish.py` exercise both scripts against
a local fake API; they never contact a real server.

## License

The build scripts in this repository are copyright Carlos G. Sarmiento and are
licensed under the GNU General Public License, version 3 or (at your option)
any later version (`GPL-3.0-or-later`). See [COPYING](COPYING).

bees is upstream software, copyright Zygo Blaxell, licensed GPL-3.0-or-later:
[Zygo/bees](https://github.com/Zygo/bees). Every release includes the exact
upstream source archive (`bees-source.tar.gz`), its `COPYING` and
`BUILDINFO.txt`, which records the tag, commit, source checksum, compiler and
wrapper version.
