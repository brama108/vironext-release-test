# Stage 1: validate configuration and repository scope

## Purpose

This stage proves that one `pipeline.yaml` is syntactically valid, conforms to
the shared schema, uses safe repository paths, and names the complete set of
workflow rules that use its Conda environment. It changes no files.

The examples use `sm_python315`. Run them from the repository root.

## Manual reproduction

Check that the YAML files can be parsed:

```bash
validate_config=containers/sm_python315/pipeline.yaml
conda run -n container-pipeline python -c '
import pathlib, sys, yaml
path = pathlib.Path(sys.argv[1])
data = yaml.safe_load(path.read_text())
assert isinstance(data, dict), "configuration must be a mapping"
print(yaml.safe_dump(data, sort_keys=False))
' "${validate_config}"
```

Validate it against the JSON Schema:

```bash
conda run -n container-pipeline python -c '
import pathlib, sys, yaml
from jsonschema import Draft202012Validator
config = yaml.safe_load(pathlib.Path(sys.argv[1]).read_text())
schema = yaml.safe_load(pathlib.Path(sys.argv[2]).read_text())
errors = sorted(Draft202012Validator(schema).iter_errors(config), key=lambda e: list(e.path))
for error in errors:
    print(f"{list(error.path)}: {error.message}")
raise SystemExit(bool(errors))
' "${validate_config}" containers/pipeline.schema.yaml
```

Print the configured identity and expected rules:

```bash
conda run -n container-pipeline python -c '
import pathlib, sys, yaml
d = yaml.safe_load(pathlib.Path(sys.argv[1]).read_text())
for key in ("tool", "conda_env", "container_key", "image_name", "image_version"):
    print(f"{key}: {d[key]}")
print("expected_rules:")
for rule in d["integration"]["expected_rules"]:
    print(f"  {rule}")
' "${validate_config}"
```

Find every literal use of the configured environment in production rules:

```bash
validate_env=sm_python315
grep -R -n --include='*.smk' --include='Snakefile' \
  -E "conda:[[:space:]]*['\"]?([^'\"]*/)?${validate_env}(\.yml)?['\"]?" \
  workflow
```

Inspect every reported rule block and compare its rule name with
`integration.expected_rules`. The lists must match exactly; an omitted rule
means that integration would be incomplete.

Check configured paths without creating them:

```bash
conda run -n container-pipeline python -c '
import pathlib, sys, yaml
root = pathlib.Path.cwd().resolve()
d = yaml.safe_load(pathlib.Path(sys.argv[1]).read_text())
for key in ("definition", "fixture_dir", "smoke_test", "result_root"):
    path = (root / d[key]).resolve()
    path.relative_to(root)
    print(f"{key}: {path} (inside repository)")
' "${validate_config}"
```

## Expected result and recovery

All parsing and schema commands return zero, all paths remain under the
repository root, and discovered rule names equal the configured list. Fix the
configuration or rule list rather than bypassing a mismatch.
