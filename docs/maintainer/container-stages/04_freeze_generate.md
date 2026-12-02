# Stage 4: generate frozen inputs

## Purpose

The first freeze resolves exact Conda and pip artifacts, renders the Apptainer
definition, and calculates build and fixture manifests. It deliberately leaves
the state at `prepared` until these files have been reviewed and committed.

## Manual reproduction

Set the tool and create the explicit Conda lock used by the pipeline:

```bash
freeze_tool=sm_python315
freeze_dir="containers/${freeze_tool}"
conda list --name "${freeze_tool}" --explicit --md5 \
  > "${freeze_dir}/environment.conda-linux-64.lock.txt"
```

Inspect pip requirements. Every non-comment requirement must be pinned and
contain one or more `--hash=sha256:...` entries:

```bash
sed -n '1,240p' "${freeze_dir}/requirements-pip.txt"
```

For a missing hash, download the exact Linux x86-64 wheel into a disposable
directory and calculate it. Repeat for every requirement and add the resulting
hash to `requirements-pip.txt`:

```bash
freeze_wheels="$(mktemp -d /tmp/vironext-pip-hashes.XXXXXX)"
conda run -n container-pipeline python -m pip download \
  --only-binary=:all: --no-deps \
  --platform manylinux2014_x86_64 --implementation cp \
  --dest "${freeze_wheels}" 'PACKAGE==VERSION'
sha256sum "${freeze_wheels}"/*
```

The definition is generated from `image_name`, `image_version`, the pinned base
digest, frozen filenames, and smoke-test type. Compare it with another generated
definition and confirm these mandatory labels:

```bash
sed -n '1,260p' "${freeze_dir}/${freeze_tool}.def"
grep -n 'org.opencontainers.image' "${freeze_dir}/${freeze_tool}.def"
```

Generate manifests only after enumerating the intended files. For the build
manifest, hash exactly the configuration, source environment, exported
environment, explicit lock, pip requirements, installed inventory, smoke test,
and definition:

```bash
sha256sum \
  "${freeze_dir}/pipeline.yaml" \
  "workflow/envs/${freeze_tool}.yml" \
  "${freeze_dir}/environment.yml" \
  "${freeze_dir}/environment.conda-linux-64.lock.txt" \
  "${freeze_dir}/requirements-pip.txt" \
  "${freeze_dir}/installed-packages.txt" \
  "${freeze_dir}/smoke-test.py" \
  "${freeze_dir}/${freeze_tool}.def" \
  > "${freeze_dir}/BUILD_INPUT_SHA256SUMS"
```

Use the configured smoke-test filename when it is a shell script. Create the
fixture manifest without hashing the manifest itself:

```bash
find "tests/container/${freeze_tool}" -type f \
  ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum \
  > "tests/container/${freeze_tool}/SHA256SUMS"
```

Verify both immediately:

```bash
sha256sum --check "${freeze_dir}/BUILD_INPUT_SHA256SUMS"
sha256sum --check "tests/container/${freeze_tool}/SHA256SUMS"
```

## Expected result and recovery

All manifest entries report `OK`, but Git reports generated or modified files.
That pending state is intentional. Do not manually mark the state `frozen` and
do not build before completing the review and commit stages.
