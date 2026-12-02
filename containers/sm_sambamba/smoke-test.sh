#!/usr/bin/env bash

# Intended Use
# ------------
# Run inside the Sambamba candidate sandbox and SIF to verify its exact version
# and the production-relevant filtering and counting behavior used by ViroNEXT.
#
# Usage
# -----
# Execute `bash smoke-test.sh` inside the candidate container environment.
#
# Functions
# ---------
# This script defines no shell functions. It executes checks sequentially.
#
# Imported Custom Functions
# -------------------------
# None. The script calls installed command-line tools and shell built-ins.
#
# Workflow
# --------
# Inputs are installed Sambamba and a writable temporary directory. The script
# creates synthetic alignments, exercises sorting, indexing, filters, and
# reference counts, removes temporary data, and outputs a success record.

# Stop on the first error, reject unset variables, and propagate failures from
# any command in a pipeline.
set -euo pipefail

expected_version="1.0.0"
version_output="$(sambamba --version 2>&1)"
actual_version="$(printf '%s\n' "$version_output" | awk '$1 == "sambamba" { print $2; exit }')"

if [[ "$actual_version" != "$expected_version" ]]; then
    printf 'ERROR: expected Sambamba %s, found %s\n' \
        "$expected_version" "$actual_version" >&2
    exit 1
fi

# A host TMPDIR such as /scratch may not be visible inside Apptainer. Use it
# only when it exists and is writable; otherwise use the container's /tmp.
test_tmpdir="${TMPDIR:-/tmp}"
if [[ ! -d "$test_tmpdir" || ! -w "$test_tmpdir" ]]; then
    test_tmpdir="/tmp"
fi

if [[ ! -d "$test_tmpdir" || ! -w "$test_tmpdir" ]]; then
    printf 'ERROR: no writable temporary directory is available: %s\n' \
        "$test_tmpdir" >&2
    exit 1
fi

# Sambamba's sort command reads TMPDIR itself for intermediate files, so export
# the validated in-container location rather than leaving a bad host value.
export TMPDIR="$test_tmpdir"

test_dir="$(mktemp -d "$test_tmpdir/sm-sambamba-test.XXXXXX")"
trap 'rm -rf -- "$test_dir"' EXIT
cd "$test_dir"

# The records deliberately cover the workflow's filter boundaries:
# - MAPQ 0 and 20 are retained by the first filter, while MAPQ 10 is removed;
# - XA/SA-tagged, unmapped, and secondary records are removed by the unique
#   mapping filter;
# - four refA records have MAPQ 60 for the unambiguous-alignment count.
{
    printf '@HD\tVN:1.6\tSO:unsorted\n'
    printf '@SQ\tSN:refA\tLN:100\n'
    printf '@SQ\tSN:refB\tLN:100\n'
    printf 'low0\t0\trefA\t1\t0\t10M\t*\t0\t0\tACGTACGTAC\tIIIIIIIIII\n'
    printf 'mid10\t0\trefA\t2\t10\t10M\t*\t0\t0\tCGTACGTACG\tIIIIIIIIII\n'
    printf 'high20\t0\trefA\t3\t20\t10M\t*\t0\t0\tGTACGTACGT\tIIIIIIIIII\n'
    printf 'unique60\t0\trefA\t4\t60\t10M\t*\t0\t0\tTACGTACGTA\tIIIIIIIIII\n'
    printf 'xa60\t0\trefA\t5\t60\t10M\t*\t0\t0\tACGTACGTAC\tIIIIIIIIII\tXA:Z:refB,+1,10M,0;\n'
    printf 'sa60\t0\trefA\t6\t60\t10M\t*\t0\t0\tCGTACGTACG\tIIIIIIIIII\tSA:Z:refB,1,+,10M,60,0;\n'
    printf 'secondary60\t256\trefA\t7\t60\t10M\t*\t0\t0\tGTACGTACGT\tIIIIIIIIII\n'
    printf 'refB60\t0\trefB\t1\t60\t10M\t*\t0\t0\tTACGTACGTA\tIIIIIIIIII\n'
    printf 'unmapped0\t4\t*\t0\t0\t*\t*\t0\t0\tACGTACGTAC\tIIIIIIIIII\n'
} > input.sam

# Create the sorted and indexed BAM needed for region queries. These setup
# commands also confirm that the installed executable can read SAM, write BAM,
# sort with multiple threads, and create an index.
sambamba view --sam-input -f bam -o unsorted.bam input.sam \
    2> create-bam.log
sambamba sort -t 2 -o sorted.bam unsorted.bam \
    2> sort.log
sambamba index -t 2 sorted.bam \
    2> index.log

test -s sorted.bam
test -s sorted.bam.bai

# Reproduce filter_by_mapQ: retain MAPQ < 1 or MAPQ >= 20. Eight of the nine
# synthetic records satisfy the expression; only mid10 is excluded.
sambamba view -t 2 -h -f sam \
    -F "(mapping_quality<1 or mapping_quality>=20)" \
    sorted.bam \
    -o mapq-filtered.sam \
    2> mapq-filter.log

[[ "$(grep -vc '^@' mapq-filtered.sam)" == "8" ]]
! grep -q $'^mid10\t' mapq-filtered.sam
grep -q $'^low0\t' mapq-filtered.sam
grep -q $'^high20\t' mapq-filtered.sam

# Reproduce adjust_multimappers on SAM input. Only high20, unique60, and
# refB60 are mapped primary records with MAPQ >= 1 and no XA or SA tag.
sambamba view -t 2 -h --sam-input -f sam \
    -F "mapping_quality >= 1 and not (unmapped or secondary_alignment) and not ([XA] != null or [SA] != null)" \
    mapq-filtered.sam \
    -o unique.sam \
    2> unique-filter.log

[[ "$(grep -vc '^@' unique.sam)" == "3" ]]
for expected_read in high20 unique60 refB60; do
    grep -q "^${expected_read}"$'\t' unique.sam
done
for excluded_read in low0 xa60 sa60 secondary60 unmapped0; do
    ! grep -q "^${excluded_read}"$'\t' unique.sam
done

# Reproduce the two reference-specific counting commands. refA contains seven
# mapped records in total, four of which have MAPQ >= 60.
total_refa="$(sambamba view -t 2 -f sam sorted.bam refA \
    2> total-refa.log | wc -l)"
unambiguous_refa="$(sambamba view -t 2 -f sam \
    -F "(mapping_quality>=60)" sorted.bam refA \
    2> unambiguous-refa.log | wc -l)"

[[ "$total_refa" == "7" ]]
[[ "$unambiguous_refa" == "4" ]]

printf 'Sambamba smoke test passed: sambamba=%s total_refA=%s unambiguous_refA=%s\n' \
    "$actual_version" "$total_refa" "$unambiguous_refa"
