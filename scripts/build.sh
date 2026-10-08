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
curl --fail --location --silent --show-error \
  "https://codeload.github.com/$UPSTREAM_REPOSITORY/tar.gz/$UPSTREAM_COMMIT" -o "$archive"
UPSTREAM_SHA256="$(sha256sum "$archive" | cut -d ' ' -f1)"
mkdir "$work/source"
tar -xzf "$archive" --strip-components=1 -C "$work/source"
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
