#!/bin/bash
# Source this file to export <KEY>_VERSION, <KEY>_SHA256 and <KEY>_URL for every
# entry in versions.json (e.g. OPEN_MPI_VERSION, OPEN_MPI_URL), and to get the
# fetch_verify helper. Requires jq.

_versions_json="${VERSIONS_JSON:-/opt/nhc-build/versions.json}"

eval "$(jq -r '
    to_entries[] | .key as $k | .value as $v
    | ($v | with_entries(select(.value | type == "string"))
        | . + {major_minor: (.version | split(".")[:2] | join("."))}) as $s
    | (reduce ($s | to_entries[] | select(.key != "url")) as $e
        ($s.url; gsub("\\{" + $e.key + "\\}"; $e.value))) as $url
    | ($k | ascii_upcase) as $K
    | "export \($K)_VERSION=\($s.version | @sh) \($K)_SHA256=\($s.sha256 | @sh) \($K)_URL=\($url | @sh)"
' "$_versions_json")"

# fetch_verify <url> <sha256> <output-file>: download and fail on checksum mismatch
fetch_verify() {
    wget -q -O "$3" "$1" && echo "$2  $3" | sha256sum -c -
}
