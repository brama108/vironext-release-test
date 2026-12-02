# Stage 12: apply and validate workflow integration

## Purpose

This stage applies the reviewed container mapping and rule directives, keeps
Conda directives for rollback, and proves that the configured production target
can construct a Snakemake DAG.

## Manual application

Repeat the preview in [Stage 11](11_integrate_preview.md), then apply explicitly:

```bash
apply_tool=sm_python315
apply_state="test-results/containerization/${apply_tool}/state.json"
apply_sif="$(conda run -n container-pipeline python -c \
  'import json,sys; print(json.load(open(sys.argv[1]))["sif_path"])' \
  "${apply_state}")"
apply_commit="$(conda run -n container-pipeline python -c \
  'import json,sys; print(json.load(open(sys.argv[1]))["build_input_commit"])' \
  "${apply_state}")"
apply_version="$(conda run -n container-pipeline python -c \
  'import pathlib,sys,yaml; print(yaml.safe_load(pathlib.Path(sys.argv[1]).read_text())["image_version"])' \
  "containers/${apply_tool}/pipeline.yaml")"
apply_registry_base="$(conda run -n container-pipeline python -c \
  'import pathlib,sys,yaml; print(yaml.safe_load(pathlib.Path(sys.argv[1]).read_text())["registry_base"])' \
  "containers/${apply_tool}/pipeline.yaml")"
apply_reference="${apply_registry_base}/${apply_tool}:${apply_version}-${apply_commit:0:12}"
python containers/integrate-container.py \
  --conda-env "${apply_tool}" \
  --container-key "${apply_tool}" \
  --sif "${apply_sif}" \
  --container-reference "${apply_reference}" \
  --apply
conda run --no-capture-output -n git git diff -- config workflow
```

Confirm both central configuration files contain the same public GHCR URI and
each affected rule contains both its original `conda:` directive and the
intended `container:` mapping. The local SIF path must remain only in state and
validation evidence.

## Manual production dry-run

Create the isolated example input used by the controller:

```bash
apply_run_id="$(conda run -n container-pipeline python -c \
  'import json,sys; print(json.load(open(sys.argv[1]))["run_id"])' \
  "${apply_state}")"
apply_work="test-results/containerization/${apply_tool}/runs/${apply_run_id}/manual-integration-dryrun"
mkdir -p "${apply_work}/fastqs" "${apply_work}/cache"
ln -s "$(pwd)/example/data/cs063_R1_001.fastq.gz" \
  "${apply_work}/fastqs/container_dryrun_R1_001.fastq.gz"
```

Run the same DAG construction check:

```bash
env XDG_CACHE_HOME="${apply_work}/cache" \
  conda run --no-capture-output -n snakemake snakemake \
  --snakefile "$(pwd)/workflow/Snakefile" \
  --directory "${apply_work}" \
  --dry-run quality_metrics/container_dryrun.txt \
  | tee "${apply_work}/production-dry-run.log"
```

If the link already exists, verify it points to the expected example rather
than replacing it blindly. A successful dry-run validates DAG construction and
paths; it does not execute tools or approve the release.
