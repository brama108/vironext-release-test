# Stage 5: review generated freeze inputs

## Purpose

This human gate checks that the generated dependency resolution, definition,
test fixture, and manifests describe the intended container before any commit
binds them as trusted build inputs.

## Manual reproduction

Verify both manifests:

```bash
review_tool=sm_python315
sha256sum --check "containers/${review_tool}/BUILD_INPUT_SHA256SUMS"
sha256sum --check "tests/container/${review_tool}/SHA256SUMS"
```

List the exact protected paths:

```bash
awk '{sub(/^[0-9a-f]+  /, ""); print}' \
  "containers/${review_tool}/BUILD_INPUT_SHA256SUMS"
awk '{sub(/^[0-9a-f]+  /, ""); print}' \
  "tests/container/${review_tool}/SHA256SUMS"
```

Review dependency sources and hashes:

```bash
sed -n '1,260p' "containers/${review_tool}/environment.conda-linux-64.lock.txt"
sed -n '1,260p' "containers/${review_tool}/requirements-pip.txt"
sed -n '1,260p' "containers/${review_tool}/installed-packages.txt"
```

Review the complete definition, labels, installation steps, environment, and
test section:

```bash
sed -n '1,320p' "containers/${review_tool}/${review_tool}.def"
grep -n -E '^%|org\.opencontainers|micromamba|pip install|smoke-test' \
  "containers/${review_tool}/${review_tool}.def"
```

Execute the source smoke test in the reference environment:

```bash
conda run --no-capture-output -n "${review_tool}" \
  python "containers/${review_tool}/smoke-test.py"
```

For a shell smoke test, replace `python` with `bash`. Review every fixture file
and compare the working-tree changes:

```bash
find "tests/container/${review_tool}" -type f -print | sort
conda run --no-capture-output -n git git diff -- \
  "containers/${review_tool}" "tests/container/${review_tool}"
conda run --no-capture-output -n git git status --short
```

## Review decision

Proceed only when the versions, channels, hashes, base digest, labels, smoke
test, expected outputs, and manifest scope are acceptable. Record concerns in
the review documents; do not hide an unresolved dependency or fixture issue by
committing it.
