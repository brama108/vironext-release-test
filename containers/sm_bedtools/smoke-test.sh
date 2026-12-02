#!/usr/bin/env bash

set -euo pipefail

expected_version="2.31.0"
version_output="$(bedtools --version)"
actual_version="$(printf '%s\n' "$version_output" | awk '{ sub(/^v/, "", $2); print $2 }')"

if [[ "$actual_version" != "$expected_version" ]]; then
    printf 'ERROR: expected Bedtools %s, found %s\n' \
        "$expected_version" "$actual_version" >&2
    exit 1
fi

# The production workflow calls both the multicall executable and the legacy
# bamToBed entry point. Confirm that both launch from the installed package.
command -v bedtools >/dev/null
command -v bamToBed >/dev/null

test_tmpdir="${TMPDIR:-/tmp}"
if [[ ! -d "$test_tmpdir" || ! -w "$test_tmpdir" ]]; then
    test_tmpdir="/tmp"
fi

if [[ ! -d "$test_tmpdir" || ! -w "$test_tmpdir" ]]; then
    printf 'ERROR: no writable temporary directory is available: %s\n' \
        "$test_tmpdir" >&2
    exit 1
fi

test_dir="$(mktemp -d "$test_tmpdir/sm-bedtools-test.XXXXXX")"
trap 'rm -rf -- "$test_dir"' EXIT
cd "$test_dir"

# Sorted intervals include overlapping and separated regions on two
# chromosomes. This exercises the merge behavior used by merge_regions.
cat > intervals.bed <<'BED'
chrA	0	10
chrA	5	15
chrA	20	25
chrB	10	20
chrB	15	25
BED

cat > expected-merged.bed <<'BED'
chrA	0	15
chrA	20	25
chrB	10	25
BED

bedtools merge -i intervals.bed > merged.bed
cmp expected-merged.bed merged.bed

# Exercise genomecov without relying on another bioinformatics package during
# the image's embedded test. The external fixture separately tests -ibam.
cat > genome.sizes <<'SIZES'
chrA	100
chrB	80
SIZES

cat > expected-coverage.bedgraph <<'BEDGRAPH'
chrA	0	5	1
chrA	5	10	2
chrA	10	15	1
chrA	20	25	1
chrB	10	15	1
chrB	15	20	2
chrB	20	25	1
BEDGRAPH

bedtools genomecov -i intervals.bed -g genome.sizes -bg > coverage.bedgraph
cmp expected-coverage.bedgraph coverage.bedgraph

printf 'Bedtools smoke test passed: bedtools=%s\n' "$actual_version"
