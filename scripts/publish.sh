#!/usr/bin/env bash
set -euo pipefail
tag="$(jq -er .tag selection.json)"
upstream_commit="$(jq -er .commit selection.json)"
upstream_repository="$(jq -er .repository selection.json)"
api="$FORGEJO_URL/api/v1/repos/$FORGEJO_REPO"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
# Keep the token out of curl's argv (visible in ps and /proc): curl reads the
# header from a private file instead.
auth="$work/auth-header"
(umask 077 && printf 'Authorization: token %s\n' "$FORGEJO_TOKEN" > "$auth")
(cd dist && sha256sum --check --status SHA256SUMS)
# An existing tag must point at this exact reviewed build-wrapper commit.
status="$(curl --silent --show-error -H @"$auth" -o "$work/tag.json" -w '%{http_code}' "$api/tags/$tag")"
case "$status" in
  200) jq -e --arg sha "$FORGEJO_SHA" '.commit.sha == $sha' "$work/tag.json" >/dev/null ;;
  404) ;;
  *) printf 'Tag lookup failed: HTTP %s\n' "$status" >&2; exit 1 ;;
esac
jq -n --arg tag "$tag" --arg sha "$FORGEJO_SHA" --arg upstream "$upstream_commit" --arg repository "$upstream_repository" \
  '{tag_name:$tag, target_commitish:$sha, name:("Bees " + $tag), draft:true, prerelease:false,
    body:("Upstream repository: " + $repository + "\nUpstream tag: " + $tag + "\nUpstream commit: " + $upstream + "\nLinux x86-64; AlmaLinux 10 / glibc 2.39+. C++/GCC runtimes embedded. SHA256SUMS, corresponding source, COPYING and BUILDINFO attached.")}' > "$work/create.json"
curl --fail --silent --show-error -X POST -H @"$auth" \
  -H 'Content-Type: application/json' --data-binary @"$work/create.json" \
  "$api/releases" > "$work/release.json"
release_id="$(jq -er '.id' "$work/release.json")"
[[ "$release_id" =~ ^[0-9]+$ ]]
for asset in bees-linux-x86_64 SHA256SUMS bees-source.tar.gz COPYING BUILDINFO.txt; do
  curl --fail --silent --show-error -X POST -H @"$auth" \
    --form "attachment=@dist/$asset" "$api/releases/$release_id/assets?name=$asset" > "$work/asset.json"
  jq -e --arg name "$asset" --argjson size "$(stat -c %s "dist/$asset")" \
    '.name == $name and .size == $size' "$work/asset.json" >/dev/null
done
# Keep partial uploads private: publish only after every intended asset uploaded.
curl --fail --silent --show-error -X PATCH -H @"$auth" \
  -H 'Content-Type: application/json' --data-binary '{"draft":false}' \
  "$api/releases/$release_id" > "$work/published.json"
jq -e --arg tag "$tag" '.tag_name == $tag and .draft == false' "$work/published.json" >/dev/null
printf 'Published %s\n' "$tag"
