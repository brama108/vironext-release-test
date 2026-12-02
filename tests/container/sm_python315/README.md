# Python reporting container fixture

## Purpose and production scope

This fixture tests the `compute_quality_metrics` production behavior using the
same `workflow/scripts/qm_metrics.py` script, parameters, Conda environment,
and container mapping as the workflow rule.

| Production rule | Fixture rule | Expected behavior |
|---|---|---|
| `compute_quality_metrics` | `compute_quality_metrics_fixture` | Read identification and ground-truth tables; write metrics text and a Plotly/Kaleido JPEG |

<mark>Other production rules using `sm_python315` are outside this fixture and need
separate coverage before broad container approval.</mark>

## Layout

```text
tests/container/sm_python315/
├── README.md
├── SHA256SUMS
├── Snakefile
├── input/
│   ├── final_identification.tsv
│   └── ground_truth.tsv
└── expected/quality_metrics/
    ├── fixture.jpg
    └── fixture.txt
```

## Test data and expected-result provenance

- Input: a final-identification table and ground-truth table used by
  `qm_metrics.py`.
- Input origin and permission: <mark>not recorded in the repository.</mark>
- Synthetic-data generation: <mark>not recorded.</mark>
- Expected result source: committed `fixture.txt` and `fixture.jpg`; the
  detailed SOP says they were copied from an approved baseline, but the source
  <mark>execution identifier and independent approver are not recorded here.</mark>
- Reference versions: Python 3.15.0, NumPy 2.5.4, pandas 3.0.6, Plotly 5.24.1,
  Kaleido 0.2.1.
- Independent/manual correctness review: <mark>not recorded.</mark>
- Limitation: runtime outputs retain sample name
  `micop_low_complex_formattted_headers`, while accepted files use `fixture`.
  Compare contents rather than filenames.

## External resources and runtime

- No network access is required during the fixture run.
- Bind the repository into Apptainer at the same absolute path.
- Use `--cleanenv` for local Apptainer so a host `TMPDIR=/scratch` that is not
  available inside the container is not inherited by Kaleido/Chromium.
- Production databases and other external resources are not exercised.

## Output comparison policy

- Outputs: metrics text and JPEG.
- Method: exact byte/SHA-256 comparison while ignoring filename differences.
- Normalization/tolerance: none.
- Expected nondeterminism: none observed; all accepted, Conda, local
  Apptainer, and SLURM outputs were byte-identical in the recorded run.
- Acceptance: text must equal `3,500,150,100.0,100.0,100.0`; JPEG must match
  the accepted file exactly.

## Verify and run

Verify committed fixture files from the repository root:

```bash
sha256sum --check tests/container/sm_python315/SHA256SUMS
```

Representative Conda run:

```bash
snakemake \
  --snakefile tests/container/sm_python315/Snakefile \
  --software-deployment-method conda \
  --cores 2 \
  --config \
    resultdir=test-results/containerization/sm_python315/conda \
    container=containers/sif/sm_python315-v1.sif
```

Representative local Apptainer run:

```bash
snakemake \
  --snakefile tests/container/sm_python315/Snakefile \
  --software-deployment-method apptainer \
  --apptainer-args "--bind $PWD:$PWD --cleanenv" \
  --cores 2 \
  --config \
    resultdir=test-results/containerization/sm_python315/apptainer \
    container=containers/sif/sm_python315-v1.sif
```

The SLURM run uses `profiles/apptainer-slurm` with the same fixture Snakefile,
result directory `test-results/containerization/sm_python315/apptainer-slurm`,
and container path. The controller supplies the current repository path through
`--bind` and adds `--cleanenv`; the profile contains no user-specific path.
<mark>Exact submission evidence/logs were not retained.</mark>

Generated evidence is not an accepted baseline and should not be committed as
routine output.
