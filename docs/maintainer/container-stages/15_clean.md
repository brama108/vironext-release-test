# Stage 15: preview and perform cleanup

## Purpose

Cleanup resets documentation, freeze products, or the entire generated run.
The controller is preferred because it validates exact paths, refuses symlinks,
restores templates, and updates state atomically. Manual deletion is documented
only for diagnosis and emergency recovery.

## Discover exact targets without deleting

```bash
clean_tool=sm_python315
find "containers/${clean_tool}" -maxdepth 1 -type f -print | sort
find "test-results/containerization/${clean_tool}" -maxdepth 3 -print | sort
conda run -n container-pipeline python -m json.tool \
  "test-results/containerization/${clean_tool}/state.json"
```

The three target groups are:

```text
document:
  containers/<tool>/DEPENDENCY_REVIEW.md
  containers/<tool>/VALIDATION.md
  containers/<tool>/VALIDATION.generated.md
  current run/review/

freeze:
  containers/<tool>/environment.conda-linux-64.lock.txt
  containers/<tool>/<tool>.def
  containers/<tool>/BUILD_INPUT_SHA256SUMS

all:
  all freeze targets plus environment.yml, installed-packages.txt,
  requirements-pip.txt, both review documents, VALIDATION.generated.md,
  result_root/runs/, and state.json
```

Fixtures, `pipeline.yaml`, `review-input.yaml`, and the configured smoke test
are preserved.

## Safe controller preview and application

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config "containers/${clean_tool}/pipeline.yaml" \
  clean --stage document

conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config "containers/${clean_tool}/pipeline.yaml" \
  clean --stage document --apply
```

Replace `document` with `freeze` or `all` only after reviewing the preview.

## Manual recovery principles

Before any manual removal:

```bash
test ! -L "test-results/containerization/${clean_tool}/runs"
realpath "test-results/containerization/${clean_tool}/runs"
```

Confirm the resolved path is exactly the selected tool's `result_root/runs`.
Back up retained SIFs, logs, reviews, and evidence first. Restore document files
with ordinary copies from `TEMPLATES/containers/tool/`, not by reconstructing
them from memory. Do not manually edit state backward unless the corresponding
generated outputs were removed and an independent reviewer has checked the
result. Prefer repairing the cause of a controller cleanup failure, such as a
still-running process holding NFS files, and then rerun the controller.
