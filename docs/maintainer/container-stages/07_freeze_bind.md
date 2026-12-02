# Stage 7: bind frozen inputs to Git

## Purpose

The second freeze proves that all protected inputs are committed and unchanged,
then records the current full Git SHA as `build_input_commit` and advances from
`prepared` to `frozen`.

## Manual reproduction

Recheck the hashes:

```bash
bind_tool=sm_python315
bind_build="containers/${bind_tool}/BUILD_INPUT_SHA256SUMS"
bind_fixture="tests/container/${bind_tool}/SHA256SUMS"
sha256sum --check "${bind_build}"
sha256sum --check "${bind_fixture}"
```

Extract every protected path and require Git cleanliness for that exact set:

```bash
mapfile -t bind_paths < <(
  awk '{sub(/^[0-9a-f]+  /, ""); print}' "${bind_build}" "${bind_fixture}"
)
bind_paths+=("${bind_build}" "${bind_fixture}")
conda run --no-capture-output -n git git status --porcelain -- \
  "${bind_paths[@]}"
```

The last command must print nothing. Obtain and inspect the binding commit:

```bash
bind_commit="$(conda run -n git git rev-parse HEAD)"
printf '%s\n' "${bind_commit}"
conda run --no-capture-output -n git git show --stat "${bind_commit}"
```

Confirm the state is currently `prepared`:

```bash
conda run -n container-pipeline python -c '
import json, pathlib, sys
d = json.loads(pathlib.Path(sys.argv[1]).read_text())
assert d["stage"] == "prepared", d["stage"]
print(d["stage"])
' "test-results/containerization/${bind_tool}/state.json"
```

## State recording and recovery

The controller performs the state update atomically and should normally be
rerun for this final operation. If manual checks pass but the controller still
fails, preserve the state file and error message; do not hand-edit it without
independent review. A manually mistyped commit would invalidate all later
revision checks.
