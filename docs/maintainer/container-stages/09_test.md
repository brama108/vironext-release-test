# Stage 9: reproduce functional validation

## Purpose

Functional validation runs the same reviewed fixture through the reference
Conda environment, the local SIF, and the Slurm SIF profile. It compares the
sorted SHA-256 values of every nonempty output file.

## Mandatory normal review

Routine review verifies the accepted fixture manifest, retained logs, and
recorded comparison; it does not repeat all three executions:

```bash
sha256sum --check "tests/container/sm_python315/SHA256SUMS"
cat "test-results/containerization/sm_python315/runs/<run-id>/evidence/snakemake-version.txt"
conda run -n container-pipeline python -m json.tool \
  "test-results/containerization/sm_python315/runs/<run-id>/functional/functional-validation.json"
```

Inspect `conda.log`, `local-sif.log`, and `slurm-sif.log`. Confirm that all three
hash lists equal the accepted output hashes and that no execution failed.

## Optional independent reproduction

Repeat the commands below only when evidence is missing or contradictory, the
fixture changed, a failure needs diagnosis, or policy explicitly requires a
second execution.

## Resolve the retained candidate

```bash
test_tool=sm_python315
test_state="test-results/containerization/${test_tool}/state.json"
test_run_id="$(conda run -n container-pipeline python -c \
  'import json,sys; print(json.load(open(sys.argv[1]))["run_id"])' \
  "${test_state}")"
test_sif="$(conda run -n container-pipeline python -c \
  'import json,sys; print(json.load(open(sys.argv[1]))["sif_path"])' \
  "${test_state}")"
test_root="test-results/containerization/${test_tool}/runs/${test_run_id}/manual-test"
mkdir -p "${test_root}/cache" \
  "${test_root}/work-conda" "${test_root}/work-local-sif" \
  "${test_root}/work-slurm-sif"
sha256sum --check "tests/container/${test_tool}/SHA256SUMS"
conda run --no-capture-output -n snakemake snakemake --version \
  > "${test_root}/snakemake-version.txt"
```

## Repeat all three executions

Reference Conda environment:

```bash
env XDG_CACHE_HOME="${test_root}/cache" \
  conda run --no-capture-output -n snakemake snakemake \
  --snakefile "$(pwd)/tests/container/${test_tool}/Snakefile" \
  --directory "${test_root}/work-conda" --cores 2 \
  --conda-prefix "$(pwd)/.snakemake/conda" \
  --config "resultdir=$(pwd)/${test_root}/conda" \
  "container=$(pwd)/${test_sif}" \
  --profile "$(pwd)/profiles/conda-slurm"
```

Local SIF:

```bash
env XDG_CACHE_HOME="${test_root}/cache" \
  conda run --no-capture-output -n snakemake snakemake \
  --snakefile "$(pwd)/tests/container/${test_tool}/Snakefile" \
  --directory "${test_root}/work-local-sif" --cores 2 \
  --conda-prefix "$(pwd)/.snakemake/conda" \
  --config "resultdir=$(pwd)/${test_root}/local-sif" \
  "container=$(pwd)/${test_sif}" \
  --software-deployment-method apptainer \
  --apptainer-args "--bind $(pwd):$(pwd) --cleanenv"
```

Slurm SIF profile:

```bash
env XDG_CACHE_HOME="${test_root}/cache" \
  conda run --no-capture-output -n snakemake snakemake \
  --snakefile "$(pwd)/tests/container/${test_tool}/Snakefile" \
  --directory "${test_root}/work-slurm-sif" --cores 2 \
  --conda-prefix "$(pwd)/.snakemake/conda" \
  --config "resultdir=$(pwd)/${test_root}/slurm-sif" \
  "container=$(pwd)/${test_sif}" \
  --profile "$(pwd)/profiles/apptainer-slurm" \
  --apptainer-args "--bind $(pwd):$(pwd) --cleanenv"
```

## Compare exact output content

```bash
find "tests/container/${test_tool}/expected" -type f -size +0c \
  -exec sha256sum {} + | awk '{print $1}' | sort > "${test_root}/expected.hashes"
for test_mode in conda local-sif slurm-sif; do
  find "${test_root}/${test_mode}" -type f -size +0c \
    -exec sha256sum {} + | awk '{print $1}' | sort \
    > "${test_root}/${test_mode}.hashes"
  diff -u "${test_root}/expected.hashes" "${test_root}/${test_mode}.hashes"
done
```

Every diff must be empty. Preserve logs and outputs when a mode fails; they are
needed to distinguish container failure from scheduler, binding, or fixture
problems.
