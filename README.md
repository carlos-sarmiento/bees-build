# Bees binary builds

Build the **latest stable Zygo/bees release tag** and publish a single Linux
x86-64 executable. Tags containing `alpha`, `beta`, or `rc` are excluded
case-insensitively. Numeric versions sort numerically, not lexicographically.
Upstream uses Git tags for releases; its GitHub Releases list is empty.

## Build and publish

- `upstream.env` identifies the upstream repository. `scripts/upstream.py`
  reads every upstream tags page and selects the newest stable numeric version.
- The selection records the exact commit. Builds download that commit archive,
  never upstream main or a moving tag URL, and record the source SHA-256.
- Our binary release tag mirrors upstream, such as `v0.11`. `VERSION` separately
  identifies this build wrapper using calendar versioning.
- A complete existing release for the selected tag and exact upstream commit
  skips both compilation and publication. Incomplete or retagged releases fail
  rather than being overwritten.
- Checks run on main/master pushes, pull requests and manual dispatch. No nightly
  scheduler. PR/feature builds never publish; only the actual default branch can.
- The native curl/jq publisher creates a draft, uploads all five checked assets
  and publishes only after all uploads succeed. It uses the automatic
  repository-scoped workflow token; no new secret is created.

## Download and compatibility

Verify `bees-linux-x86_64` against attached `SHA256SUMS`, copy it to
`/usr/local/bin/bees`, and set executable permissions. Deployment tooling downloads the
binary; it does not build bees.

CI uses the floating almalinux:10 builder.
Generic x86-64 flags and embedded C++/GCC runtimes avoid extra compiler runtime
packages on the target. Normal OS glibc 2.39 or newer supplies libc/libm.
CLI checks validate the selected version banner and required worker, scan-mode
and throttle arguments. The current stable v0.11 binary passed in a clean Alma
container. It has no --version switch; the version is printed with help.

For local reproduction, first run `python3 scripts/upstream.py`, then use the
same Alma builder and packages from the workflow to run `bash scripts/build.sh`.
Selection, idempotence and draft-publication safety have local fixture tests.
Actual token permissions and released checksums still require real publication
verification before downstream rollout.

## License and source

Bees is upstream software: [Zygo/bees](https://github.com/Zygo/bees). Releases
include `bees-source.tar.gz`, COPYING and BUILDINFO, preserving GPL-3.0 and other
notices in the exact source archive. BUILDINFO records tag, commit, source
checksum, compiler and wrapper version. Consumers download only the executable.
