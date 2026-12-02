# Sambamba container fixture

This synthetic fixture tests the Sambamba behavior used by the production
workflow without using biological or institutional data.

The nine records in `input/source.sam` cover MAPQ values 0, 10, 20, and 60;
two references; an unmapped record; a secondary alignment; and records with
`XA` and `SA` tags. `input/alignment.bam` and its BAI are the fixed binary
fixture derived from that readable source with the accepted Sambamba 1.0.0
Conda environment.

Expected results were generated with the same accepted Conda environment:

- `mapq-filtered.sam`: eight records; only the MAPQ 10 record is excluded;
- `unique.sam`: `high20`, `unique60`, and `refB60` remain;
- `refA-total.txt`: seven alignments;
- `refA-unambiguous.txt`: four alignments with MAPQ at least 60.

The Snakefile writes only to the configured `resultdir`. Run checksum
verification from the repository root because `SHA256SUMS` stores
repository-relative paths.

Verify the copied fixture with:

```bash
sha256sum --check tests/container/sm_sambamba/SHA256SUMS
```
