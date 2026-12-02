# Stage 6: stage and commit reviewed inputs

## Purpose

Freeze finalization stages only manifest-controlled paths, displays the exact
staged diff, and creates a local commit only after explicit human confirmation.
It never pushes.

## Manual reproduction

Set the tool, recheck the manifests, and extract their path lists:

```bash
finalize_tool=sm_python315
finalize_build="containers/${finalize_tool}/BUILD_INPUT_SHA256SUMS"
finalize_fixture="tests/container/${finalize_tool}/SHA256SUMS"
sha256sum --check "${finalize_build}"
sha256sum --check "${finalize_fixture}"
mapfile -t finalize_paths < <(
  awk '{sub(/^[0-9a-f]+  /, ""); print}' \
    "${finalize_build}" "${finalize_fixture}"
)
finalize_paths+=("${finalize_build}" "${finalize_fixture}")
```

Stage only those paths and display their cached diff:

```bash
conda run --no-capture-output -n git git add -- "${finalize_paths[@]}"
conda run --no-capture-output -n git git diff --cached -- \
  "${finalize_paths[@]}"
```

Also check whether unrelated paths are staged:

```bash
conda run --no-capture-output -n git git diff --cached --name-status
```

After human approval, create a path-limited commit:

```bash
conda run --no-capture-output -n git git commit --only \
  -m "Freeze ${finalize_tool} container build inputs" -- \
  "${finalize_paths[@]}"
conda run --no-capture-output -n git git rev-parse HEAD
conda run --no-capture-output -n git git show --stat --oneline HEAD
```

## Expected result and recovery

The commit contains only the selected build and fixture inputs. It remains
local until a maintainer deliberately pushes it. If the displayed diff is
wrong, do not commit; correct the inputs, regenerate the manifests, and repeat
the review.
