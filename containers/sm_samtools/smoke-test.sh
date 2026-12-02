#!/usr/bin/env bash

# Intended Use
# ------------
# Run inside the SAMtools candidate sandbox and SIF to verify exact versions
# and the production-relevant commands used by ViroNEXT.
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
# Inputs are installed SAMtools/HTSlib and a writable temporary directory. The
# script creates synthetic reference and alignment data, exercises indexing,
# filtering, FASTQ conversion, coverage, and consensus, removes temporary data,
# and outputs a short success record.

# Stop on the first failed command (-e), reject unset variables (-u), and make
# a pipeline fail when any command in it fails (pipefail). These settings keep
# the test from continuing after a hidden error.
set -euo pipefail

# These versions must match the accepted Conda environment and exact lock.
expected_samtools_version="1.16.1"
expected_htslib_version="1.19"

# Read the first two lines printed by `samtools --version`. For the accepted
# installation they are "samtools 1.16.1" and "Using htslib 1.19".
version_output="$(samtools --version)"
actual_samtools_version="$(printf '%s\n' "$version_output" | awk 'NR == 1 { print $2 }')"
actual_htslib_version="$(printf '%s\n' "$version_output" | awk 'NR == 2 { print $3 }')"

# Fail with a useful message instead of merely checking that the executable
# starts. A different version could produce scientifically different output.
if [[ "$actual_samtools_version" != "$expected_samtools_version" ]]; then
    printf 'ERROR: expected SAMtools %s, found %s\n' \
        "$expected_samtools_version" "$actual_samtools_version" >&2
    exit 1
fi

if [[ "$actual_htslib_version" != "$expected_htslib_version" ]]; then
    printf 'ERROR: expected HTSlib %s, found %s\n' \
        "$expected_htslib_version" "$actual_htslib_version" >&2
    exit 1
fi

# Make an isolated temporary working directory. Apptainer tests must not write
# into the immutable image. A host TMPDIR such as /scratch may be inherited
# even when that host path is not bound into the container. Use it only when
# it exists and is writable inside the container; otherwise use /tmp.
test_tmpdir="${TMPDIR:-/tmp}"
if [[ ! -d "$test_tmpdir" || ! -w "$test_tmpdir" ]]; then
    test_tmpdir="/tmp"
fi

if [[ ! -d "$test_tmpdir" || ! -w "$test_tmpdir" ]]; then
    printf 'ERROR: no writable temporary directory is available: %s\n' \
        "$test_tmpdir" >&2
    exit 1
fi

test_dir="$(mktemp -d "$test_tmpdir/sm-samtools-test.XXXXXX")"
# Remove the synthetic data on normal exit and on any later test failure.
trap 'rm -rf -- "$test_dir"' EXIT
cd "$test_dir"

# Create a tiny reference containing one 20-base sequence, then test `faidx`.
printf '>ref\nACGTACGTACGTACGTACGT\n' > reference.fa
samtools faidx reference.fa

test -s reference.fa.fai
# A .fai row contains: sequence name, length, byte offset of the first base,
# bases per line, and bytes per line including the newline. $'...' converts
# each \t into a real tab; grep requires an exact whole-line match.
grep -Fxq $'ref\t20\t5\t20\t21' reference.fa.fai

# Build a minimal SAM file with a header and five reads. The reads deliberately
# appear in a mixed name order, but all map to the first ten bases of `ref`.
# Five identical alignments provide the depth required by the consensus test.
{
    printf '@HD\tVN:1.6\tSO:unsorted\n'
    printf '@SQ\tSN:ref\tLN:20\n'
    printf 'read5\t0\tref\t1\t60\t10M\t*\t0\t0\tACGTACGTAC\tIIIIIIIIII\n'
    printf 'read3\t0\tref\t1\t60\t10M\t*\t0\t0\tACGTACGTAC\tIIIIIIIIII\n'
    printf 'read1\t0\tref\t1\t60\t10M\t*\t0\t0\tACGTACGTAC\tIIIIIIIIII\n'
    printf 'read4\t0\tref\t1\t60\t10M\t*\t0\t0\tACGTACGTAC\tIIIIIIIIII\n'
    printf 'read2\t0\tref\t1\t60\t10M\t*\t0\t0\tACGTACGTAC\tIIIIIIIIII\n'
} > reads.sam

# Exercise conversion with `view`, coordinate sorting, multithreading, and BAI
# creation. Then confirm that the BAM, index, and five alignments exist.
samtools view -b -o reads.unsorted.bam reads.sam
samtools sort -@ 2 -o reads.sorted.bam reads.unsorted.bam
samtools index -@ 2 reads.sorted.bam

test -s reads.sorted.bam
test -s reads.sorted.bam.bai
[[ "$(samtools view -c reads.sorted.bam)" == "5" ]]

# Exercise the same BED-based region selection used by extract_subalignment.
# BED coordinates are zero-based and half-open, so 0..10 selects the aligned
# part of the reference. All five reads must remain in the selected output.
printf 'ref\t0\t10\n' > regions.bed
samtools view --region-file regions.bed -o selected.bam reads.sorted.bam
[[ "$(samtools view -c selected.bam)" == "5" ]]

# Convert the alignments back to FASTQ, as the workflow does. Every FASTQ
# record begins with @read, so exactly five such lines are expected.
samtools fastq -@ 2 reads.sorted.bam > reads.fastq
[[ "$(grep -c '^@read' reads.fastq)" == "5" ]]

# Generate the ordinary tab-separated coverage table. In its data row, verify
# the reference name, reference length, mapped-read count, and covered bases.
samtools coverage reads.sorted.bam > coverage.tsv
awk -F '\t' '
    NR == 2 && $1 == "ref" && $3 == 20 && $4 == 5 && $5 == 10 { ok = 1 }
    END { exit !ok }
' coverage.tsv

# Test the workflow's streamed form: SAM -> sort on standard input -> coverage
# on standard input. It must produce the same table as the file-based command.
samtools view -h reads.sam \
    | samtools sort - \
    | samtools coverage - > streamed-coverage.tsv
cmp coverage.tsv streamed-coverage.tsv

# Exercise the ASCII histogram options used by generate_coverages and confirm
# that the output contains a line for the synthetic reference.
samtools coverage \
    --histogram \
    --ascii \
    --excl-flags 1536 \
    reads.sorted.bam > coverage-histogram.txt
grep -q '^ref' coverage-histogram.txt

# Exercise the exact consensus options used by generate_consensus. At depth
# five, the first ten reference bases should be called as ACGTACGTAC.
samtools consensus \
    --ambig \
    --min-depth 5 \
    --format fasta \
    --output consensus.fa \
    reads.sorted.bam
test -s consensus.fa
grep -q '^>ref' consensus.fa
grep -q 'ACGTACGTAC' consensus.fa

# Print a short success record that will be visible in the Apptainer build log.
printf 'SAMtools smoke test passed: samtools=%s htslib=%s\n' \
    "$actual_samtools_version" "$actual_htslib_version"
