#!/bin/bash
# Prints the CHANGELOG section for one version, used as GitHub release notes.
#
#   bash scripts/changelog-notes.sh 1.2.0
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-}"
if [[ -z "$VERSION" ]]; then
    echo "usage: $0 <version>  (e.g. $0 1.2.0)" >&2
    exit 2
fi

NOTES="$(awk -v ver="$VERSION" '
    index($0, "## [" ver "]") == 1 { capture = 1; next }
    capture && /^## / { exit }
    capture {
        if (!started && length($0) == 0) next
        started = 1
        print
    }
' CHANGELOG.md)"

if [[ -z "${NOTES//[[:space:]]/}" ]]; then
    echo "No CHANGELOG section found for version $VERSION" >&2
    exit 1
fi

printf '%s\n' "$NOTES"
