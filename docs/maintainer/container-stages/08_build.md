# Stage 8: build and validate the SIF

## Purpose

The build stage verifies the frozen commit and manifests, builds on a Slurm
compute node, tests both sandbox and SIF, and records artifact evidence. A
failed build must leave lifecycle state at `frozen`.

## Manual preflight

Read the recorded values and require the checked-out commit to match:

```bash
build_tool=sm_python315
build_state="test-results/containerization/${build_tool}/state.json"
build_commit="$(conda run -n container-pipeline python -c \
  'import json,sys; print(json.load(open(sys.argv[1]))["build_input_commit"])' \
  "${build_state}")"
test "$(conda run -n git git rev-parse HEAD)" = "${build_commit}"
sha256sum --check "containers/${build_tool}/BUILD_INPUT_SHA256SUMS"
sha256sum --check "tests/container/${build_tool}/SHA256SUMS"
```

## Mandatory normal review

Routine review verifies the retained artifact and evidence; it does not rebuild
the container:

```bash
sha256sum --check \
  "test-results/containerization/${build_tool}/runs/<run-id>/evidence/<sif-name>.sha256"
conda run -n apptainer apptainer inspect --json "<recorded-sif-path>"
conda run -n apptainer apptainer test "<recorded-sif-path>"
```

Also review `slurm-build.log`, the recorded package inventory, build-host facts,
and embedded revision. The revision must equal `build_input_commit`.

## Optional independent build commands

The following commands are for missing or contradictory build evidence,
artifact-integrity concerns, troubleshooting, changed inputs, registry
verification, or a policy that explicitly requires an independent rebuild.
They are not mandatory for every human review.

Run the resource-intensive operations in a Slurm batch job or allocated compute
shell, not on the login node. Choose new paths so reviewed artifacts cannot be
overwritten:

```bash
build_run="test-results/containerization/${build_tool}/manual-build-${build_commit:0:12}"
build_scratch="${SLURM_TMPDIR:-/scratch/${USER}}/vironext-${build_tool}-${SLURM_JOB_ID}"
build_sandbox="${build_scratch}/sandbox"
build_sandbox_absolute="$(realpath -m "${build_sandbox}")"
build_sif="${build_run}/artifacts/${build_tool}-manual-${build_commit:0:12}.sif"
mkdir -p "${build_run}/artifacts" "${build_run}/evidence" "${build_scratch}"

hostname > "${build_run}/evidence/build-host.txt"
uname -m > "${build_run}/evidence/architecture.txt"
cat /etc/os-release > "${build_run}/evidence/build-host-os-release.txt"
uname -srmo > "${build_run}/evidence/build-host-uname.txt"
conda run -n apptainer apptainer --version \
  > "${build_run}/evidence/apptainer-version.txt"

(
  cd "containers/${build_tool}"
  conda run --no-capture-output -n apptainer apptainer build \
    --build-arg BUILD_INPUT_COMMIT="${build_commit}" \
    --force --notest --sandbox "${build_sandbox_absolute}" \
    "${build_tool}.def"
)
conda run --no-capture-output -n apptainer apptainer test "${build_sandbox}"
conda run --no-capture-output -n apptainer apptainer build \
  --force "${build_sif}" "${build_sandbox}"
conda run --no-capture-output -n apptainer apptainer test "${build_sif}"
```

The controller also uses absolute scratch paths internally so changing the
working directory cannot redirect the sandbox.

## Manual artifact validation

```bash
conda run -n apptainer apptainer inspect --json "${build_sif}" \
  > "${build_run}/evidence/inspect.json"
conda run -n apptainer apptainer inspect --deffile "${build_sif}" \
  > "${build_run}/evidence/embedded-definition.def"
conda run -n apptainer apptainer exec --cleanenv "${build_sif}" \
  /bin/micromamba list --name base \
  > "${build_run}/evidence/installed-packages.txt"
sha256sum "${build_sif}" > "${build_sif}.sha256"
stat -c 'size_bytes=%s permissions=%A path=%n' "${build_sif}" \
  > "${build_run}/evidence/artifact-stat.txt"
grep -n 'org.opencontainers.image.revision' \
  "${build_run}/evidence/inspect.json"
```

The revision must equal `${build_commit}`. Normally rerun the controller build
after diagnosing a failure so the canonical run directory and atomic `built`
state are produced.
