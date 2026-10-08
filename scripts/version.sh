#!/usr/bin/env bash
set -euo pipefail
version="${1:-$(< VERSION)}"
[[ "$version" =~ ^[0-9]{4}\.(0[1-9]|1[0-2])\.(0[1-9]|[12][0-9]|3[01])(\.[1-9][0-9]*)?$ ]]
day="${version:0:10}"
[[ "$(date -u -d "${day//./-}" +%Y.%m.%d)" == "$day" ]]
printf 'v%s\n' "$version"
