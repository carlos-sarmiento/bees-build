#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
UPSTREAM_REPOSITORY="$(jq -er .repository selection.json)"
UPSTREAM_TAG="$(jq -er .tag selection.json)"
UPSTREAM_COMMIT="$(jq -er .commit selection.json)"
[[ "$UPSTREAM_COMMIT" =~ ^[0-9a-f]{40}$ ]]
out="$(realpath -m "${1:-dist}")"
mkdir -p "$out"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
archive="$work/source.tar.gz"
# Fetch the exact selected commit with Git rather than an unverified codeload
# tarball: Git checks every object against the commit hash recorded in
# selection.json, so the source cannot be swapped in transit or upstream
# without the commit ID changing. The corresponding-source archive is then
# produced locally from that verified tree.
git -C "$work" init --quiet source
git -C "$work/source" fetch --quiet --depth 1 \
  "https://github.com/$UPSTREAM_REPOSITORY.git" "$UPSTREAM_COMMIT"
git -C "$work/source" -c advice.detachedHead=false checkout --quiet FETCH_HEAD
[[ "$(git -C "$work/source" rev-parse HEAD)" == "$UPSTREAM_COMMIT" ]]
git -C "$work/source" fsck --no-progress --no-dangling --strict
git -C "$work/source" archive --format=tar --prefix="bees-$UPSTREAM_TAG/" HEAD | gzip -n > "$archive"
rm -rf "$work/source/.git"
UPSTREAM_SHA256="$(sha256sum "$archive" | cut -d ' ' -f1)"
make -C "$work/source" -j"${BUILD_JOBS:-4}" src BEES_VERSION="$UPSTREAM_TAG" \
  LDFLAGS='-static-libstdc++ -static-libgcc' CXXFLAGS='-march=x86-64 -mtune=generic'
install -m u=rwx,go=rx "$work/source/bin/bees" "$out/bees-linux-x86_64"
strip "$out/bees-linux-x86_64"
"$out/bees-linux-x86_64" --thread-count 2 --scan-mode 4 --throttle-factor 2 --help > "$work/help.txt" 2>&1
grep -F "bees version $UPSTREAM_TAG" "$work/help.txt"
for flag in --thread-count --scan-mode --throttle-factor; do
  grep -F -- "$flag" "$work/help.txt"
done
readelf --wide --dynamic "$out/bees-linux-x86_64" > "$work/dynamic.txt"
if grep -E 'NEEDED.*(libstdc\+\+|libgcc_s|libatomic)' "$work/dynamic.txt"; then
  printf '%s\n' 'Unexpected compiler runtime shared-library dependency' >&2
  exit 1
fi
cp "$archive" "$out/bees-source.tar.gz"
cp "$work/source/COPYING" "$out/COPYING"
{
  printf 'Upstream tag: %s\nUpstream commit: %s\nUpstream source SHA256: %s\n' "$UPSTREAM_TAG" "$UPSTREAM_COMMIT" "$UPSTREAM_SHA256"
  printf 'Target: Linux x86-64, AlmaLinux 10 / glibc 2.39; static C++/GCC runtimes\n'
  printf 'Publisher version: %s\n' "$(< VERSION)"
  g++ --version
  grep NEEDED "$work/dynamic.txt"
} > "$out/BUILDINFO.txt"
(cd "$out" && sha256sum bees-linux-x86_64 bees-source.tar.gz COPYING BUILDINFO.txt > SHA256SUMS)
