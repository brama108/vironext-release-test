# Stage 3: prepare container inputs and templates

## Purpose

Preparation copies review and fixture templates, records the live source Conda
environment, creates a pip inventory, and establishes `prepared` state. It is
non-destructive: existing reviewed files must not be overwritten.

## Manual reproduction

Set the tool and confirm the source environment exists:

```bash
prepare_tool=sm_python315
prepare_dir="containers/${prepare_tool}"
prepare_fixture="tests/container/${prepare_tool}"
test -f "workflow/envs/${prepare_tool}.yml"
conda env list
conda list --name "${prepare_tool}"
```

Create only missing directories and copy templates without overwriting files:

```bash
mkdir -p "${prepare_dir}" "${prepare_fixture}"
cp -n TEMPLATES/containers/tool/VALIDATION.md "${prepare_dir}/VALIDATION.md"
cp -n TEMPLATES/containers/tool/DEPENDENCY_REVIEW.md \
  "${prepare_dir}/DEPENDENCY_REVIEW.md"
cp -an TEMPLATES/tests/container/tool/. "${prepare_fixture}/"
```

Record the installed packages:

```bash
conda list --name "${prepare_tool}" \
  > "${prepare_dir}/installed-packages.txt"
conda list --name "${prepare_tool}" --json \
  > "/tmp/${prepare_tool}-packages.json"
```

Copy the source environment as the initial environment record:

```bash
test ! -e "${prepare_dir}/environment.yml" && \
  cp "workflow/envs/${prepare_tool}.yml" "${prepare_dir}/environment.yml"
```

Review the JSON inventory and write only pip-origin packages, pinned as
`name==version`, into `requirements-pip.txt`. The pipeline performs this
selection deterministically; the following command shows candidate pip records:

```bash
conda run -n container-pipeline python -c '
import json, sys
for item in json.load(open(sys.argv[1])):
    if item.get("channel") == "pypi":
        print("{}=={}".format(item["name"], item["version"]))
' "/tmp/${prepare_tool}-packages.json"
```

Create a smoke test only if none exists. It must initially fail visibly until a
maintainer implements real executable and behavior checks:

```bash
test -e "${prepare_dir}/smoke-test.py" || \
test -e "${prepare_dir}/smoke-test.sh" || \
printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' \
  "printf 'ERROR: implement smoke test\\n' >&2" 'exit 1' \
  > "${prepare_dir}/smoke-test.sh"
```

Do not proceed to freeze until the placeholder has been replaced and the
fixture inputs and expected outputs have been reviewed. Normally let the
controller create `review-input.yaml` and the atomic `state.json`; if manual
recovery was necessary, rerun `prepare` afterward so it validates and records
the completed preparation.

## Expected result and recovery

No pre-existing file was replaced. Review templates, inventories, fixture
layout, and smoke test exist. If the stage stopped halfway, remove only the
newly created unreviewed files or rerun `prepare`; its normal implementation
recreates missing files without overwriting retained work.
