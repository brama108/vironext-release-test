# SAMtools container fixture

## Intended Use

This fixture validates production-relevant SAMtools indexing, ASCII coverage,
and consensus behavior using small synthetic inputs and reviewed expected
outputs. It contains no personal or institutional data.

## Usage

Verify fixture integrity from the repository root:

```bash
sha256sum --check tests/container/sm_samtools/SHA256SUMS
```

Run with a selected result directory and container image:

```bash
conda run -n snakemake snakemake \
  --snakefile tests/container/sm_samtools/Snakefile \
  --software-deployment-method apptainer \
  --cores 2 \
  --config \
    resultdir=test-results/containerization/sm_samtools/apptainer \
    container=containers/sif/sm_samtools-v1.sif
```

## Workflow

The fixture reads a small BAM alignment and reference FASTA. Its rules create a
BAM index, FASTA index, ASCII coverage graph, and consensus FASTA. Generated
files are compared byte-for-byte with the files under `expected/`.

## Layout

```text
tests/container/sm_samtools/
├── README.md
├── SHA256SUMS
├── Snakefile
├── input/
│   ├── alignment.bam
│   └── reference.fasta
└── expected/
    ├── alignment.bam.bai
    ├── consensus.fasta
    ├── coverage.graph.txt
    └── reference.fasta.fai
```

The fixture inputs and expected results were copied from the previously tested
`feat/containerize-samtools` branch. Their scientific provenance and approval
must remain documented in the container validation record.
