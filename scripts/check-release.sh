#!/usr/bin/env bash
set -euo pipefail
tag="$(jq -er .tag selection.json)"
commit="$(jq -er .commit selection.json)"
api="$FORGEJO_URL/api/v1/repos/$FORGEJO_REPO/releases"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
status="$(curl --silent --show-error --output "$work/existing.json" --write-out '%{http_code}' "$api/tags/$tag")"
case "$status" in
  200)
    if ! jq -e --arg tag "$tag" --arg commit "$commit" '. as $r | (.tag_name == $tag) and (.draft == false) and (.prerelease == false) and (.body | contains("Upstream commit: " + $commit + "\n")) and all(["bees-linux-x86_64", "SHA256SUMS", "bees-source.tar.gz", "COPYING", "BUILDINFO.txt"][]; . as $name | any($r.assets[]; .name == $name and .size > 0))' "$work/existing.json" >/dev/null; then
      printf 'Existing release %s is incomplete or has a different upstream commit; refusing overwrite\n' "$tag" >&2
      exit 1
    fi
    printf 'publish=false\ntag=%s\n' "$tag" >> "$GITHUB_OUTPUT"
    printf '%s is already built; skipping build and publication\n' "$tag"
    ;;
  404) printf 'publish=true\ntag=%s\n' "$tag" >> "$GITHUB_OUTPUT" ;;
  *) printf 'Release lookup failed: HTTP %s\n' "$status" >&2; exit 1 ;;
esac
