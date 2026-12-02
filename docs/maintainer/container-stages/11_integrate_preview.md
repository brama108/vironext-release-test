# Stage 11: preview workflow integration

## Purpose

Integration preview shows which central configuration and workflow rule lines
would change. It must not modify repository files.

## Manual reproduction

Resolve the accepted SIF and ask the integration helper for its read-only plan:

```bash
preview_tool=sm_python315
preview_state="test-results/containerization/${preview_tool}/state.json"
preview_sif="$(conda run -n container-pipeline python -c \
  'import json,sys; print(json.load(open(sys.argv[1]))["sif_path"])' \
  "${preview_state}")"
preview_commit="$(conda run -n container-pipeline python -c \
  'import json,sys; print(json.load(open(sys.argv[1]))["build_input_commit"])' \
  "${preview_state}")"
preview_version="$(conda run -n container-pipeline python -c \
  'import pathlib,sys,yaml; print(yaml.safe_load(pathlib.Path(sys.argv[1]).read_text())["image_version"])' \
  "containers/${preview_tool}/pipeline.yaml")"
preview_registry_base="$(conda run -n container-pipeline python -c \
  'import pathlib,sys,yaml; print(yaml.safe_load(pathlib.Path(sys.argv[1]).read_text())["registry_base"])' \
  "containers/${preview_tool}/pipeline.yaml")"
preview_reference="${preview_registry_base}/${preview_tool}:${preview_version}-${preview_commit:0:12}"
python containers/integrate-container.py \
  --conda-env "${preview_tool}" \
  --container-key "${preview_tool}" \
  --sif "${preview_sif}" \
  --container-reference "${preview_reference}"
```

List the configured expected rules:

```bash
conda run -n container-pipeline python -c '
import pathlib, sys, yaml
d = yaml.safe_load(pathlib.Path(sys.argv[1]).read_text())
print("\n".join(sorted(d["integration"]["expected_rules"])))
' "containers/${preview_tool}/pipeline.yaml"
```

Independently locate production uses of the Conda environment:

```bash
grep -R -n --include='*.smk' --include='Snakefile' \
  -E "conda:[[:space:]]*['\"]?([^'\"]*/)?${preview_tool}(\.yml)?['\"]?" \
  workflow
```

Confirm the helper reports exactly the expected rules, proposes the public GHCR
reference for `config/config.yaml`, and retains every `conda:` directive. Check
that preview did not modify files:

```bash
conda run --no-capture-output -n git git status --short
```

If the rule sets differ, update the configuration or workflow intentionally;
do not apply a partial integration.
