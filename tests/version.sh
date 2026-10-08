#!/usr/bin/env bash
set -euo pipefail
for version in 2026.10.08 2026.10.08.1 2026.10.08.12 2024.02.29; do
  [[ "$(bash scripts/version.sh "$version")" == "v$version" ]]
done
for version in 2026.10.08.0 2026.10.08.01 2026.1.08 2026.13.08 2026.02.29 2026.11.31 1.2.3; do
  if bash scripts/version.sh "$version" >/dev/null 2>&1; then
    printf 'Invalid version accepted: %s\n' "$version" >&2
    exit 1
  fi
done
ordered="$(printf '%s\n' v2026.10.08.12 v2026.10.08 v2026.10.08.1 v2026.10.09 | sort -V)"
[[ "$ordered" == $'v2026.10.08\nv2026.10.08.1\nv2026.10.08.12\nv2026.10.09' ]]
printf '%s\n' 'Version format, dates, suffixes, canonical tags and ordering: passed'
