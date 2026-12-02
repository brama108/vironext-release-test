# Stage 2: inspect lifecycle status

## Purpose

Status is a read-only inspection of configuration identity, configured paths,
matching rules, and the current lifecycle record. It may be reproduced without
calling the controller.

## Manual reproduction

Set the selected tool and print its configuration:

```bash
status_tool=sm_python315
status_config="containers/${status_tool}/pipeline.yaml"
conda run -n container-pipeline python -m json.tool \
  "test-results/containerization/${status_tool}/state.json"
conda run -n container-pipeline python -c '
import pathlib, sys, yaml
d = yaml.safe_load(pathlib.Path(sys.argv[1]).read_text())
for key in ("tool", "conda_env", "image_name", "image_version"):
    print(f"{key}: {d[key]}")
for key in ("definition", "fixture_dir", "smoke_test", "result_root"):
    path = pathlib.Path(d[key])
    existence = "exists" if path.exists() else "not created"
    print(f"{key}: {path} ({existence})")
' "${status_config}"
```

If no state file exists, the lifecycle is `not started`. Print only the most
important recorded facts when a state file exists:

```bash
conda run -n container-pipeline python -c '
import json, pathlib, sys
path = pathlib.Path(sys.argv[1])
if not path.exists():
    print("stage: not started")
    raise SystemExit()
d = json.loads(path.read_text())
for key in ("stage", "build_input_commit", "run_id", "sif_path", "functional_evidence", "security_evidence"):
    value = d.get(key, "not recorded")
    print(f"{key}: {value}")
' "test-results/containerization/${status_tool}/state.json"
```

Confirm the recorded SIF and evidence paths exist:

```bash
find "test-results/containerization/${status_tool}" -maxdepth 4 -type f \
  -print | sort
```

Check matching rules as described in [Stage 1](01_validate.md). Status must not
create missing paths or modify `state.json`.

## Expected result and recovery

Use the reported state to select the next permitted stage. Do not manually
change the stage merely to bypass a failed prerequisite; repair or repeat the
failed operation and retain its evidence.
