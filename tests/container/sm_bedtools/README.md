# Bedtools container fixture

This synthetic fixture tests the Bedtools behavior used by the production
workflow without using biological or institutional data.

The readable `input/source.sam` contains five mapped records on two synthetic
references plus one unmapped record. Overlapping and separated alignments
exercise these production operations:

- `bamToBed -i` converts the coordinate-sorted BAM to BED;
- `bedtools merge -i` merges overlapping BED intervals;
- `bedtools genomecov -ibam ... -bg` generates bedGraph coverage intervals.

`input/alignment.bam` and its BAI are generated from `source.sam` with the
accepted SAMtools 1.16.1 environment. Expected text outputs are generated with
the accepted Bedtools 2.31.0 Conda environment.

The Snakefile writes only below the configured `resultdir`. Verify the fixture
manifest from the repository root:

```bash
sha256sum --check tests/container/sm_bedtools/SHA256SUMS
```
