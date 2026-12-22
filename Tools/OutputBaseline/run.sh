#!/bin/bash
# Records or checks the output of the conversion pipeline.
#
#   run.sh record main|page-limit    write baseline/ (only before a change, never to hide one)
#   run.sh check  main|page-limit    run again and compare with baseline/
#
# "main" is every fixture but one and takes seconds. "page-limit" converts one
# email to the 3,000-page limit, which takes minutes because layout time grows
# with the square of the page count. The two can run at the same time.
#
# Set NO_PIXELS=1 to skip page images, which depend on the macOS version.
# Fixtures come from the MailboxKit repository, expected next to this one.
set -euo pipefail
cd "$(dirname "$0")"
mode="${1:-}" part="${2:-}"
case "$mode/$part" in
record/main|record/page-limit|check/main|check/page-limit) ;;
*) echo "usage: run.sh record|check main|page-limit" >&2; exit 2 ;;
esac

fixtures="${FIXTURES:-../../../MailboxKit/Tests/Fixtures}"
python3 "$fixtures/../../Scripts/generate_fixtures.py" --check
swift build -c release --quiet

jobs_for_part() {
    if [ "$part" = page-limit ]; then
        printf '%s\0%s\0' "$fixtures/generated/page-limit.mbox" single-default
        return
    fi
    find "$fixtures" -name '*.mbox' ! -name page-limit.mbox | while read -r file; do
        for stage in parsing single-default separate-merge-bundle single-plain-bundle separate-merge; do
            printf '%s\0%s\0' "$file" "$stage"
        done
    done
}

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir "$work/$part"
# Printed dates depend on the time zone and locale, so both are fixed.
export TZ=America/Chicago OUT="$work/$part"
# xargs stops and fails if any process does.
jobs_for_part | xargs -0 -n 2 -P 6 sh -c \
    '.build/release/OutputBaseline "$0" "$OUT" "$1" -AppleLocale en_US -AppleLanguages "(en)" || exit 255'

if [ "$mode" = record ]; then
    mkdir -p baseline
    rm -rf "baseline/$part"
    mv "$work/$part" "baseline/$part"
    echo "Recorded baseline/$part"
    exit 0
fi
skip=()
[ -n "${NO_PIXELS:-}" ] && skip=(-x '*.pixels.json')
if diff -r ${skip[@]+"${skip[@]}"} "baseline/$part" "$work/$part"; then
    echo "Output of $part matches the baseline."
else
    echo "Output of $part differs from the baseline." >&2
    exit 1
fi
