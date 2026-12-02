# Migrate a validated SIF from local storage to GHCR

> **Historical record:** The `sm-python315` package documented below was
> deleted and its URI is no longer available. Current pipeline releases use
> `conda_env` unchanged as the GHCR image name, for example `sm_python315`, and
> generate the tag from `image_version` plus the first 12 characters of the
> GitLab build-input commit. Do not copy the retired URI from this record into
> an active configuration.

## Intended use

Use this procedure to publish a validated Apptainer SIF to the GitHub
Container Registry (GHCR), verify that the registry preserves the artifact,
and replace a local SIF path in the Snakemake configuration with a public
`oras://` URI.

This record describes the completed migration of `sm_python315`. Adapt the
image name, version, build revision, paths, URI, and checksums when migrating
another container.

## Historical result

At the time of this migration, the main workflow resolved `sm_python315` from:

```text
oras://ghcr.io/brama108/vironext/sm-python315:v2-61614d67fe72
```

The uploaded and downloaded SIF has this SHA-256 checksum:

```text
196038b488346402b660836bbb2238e500379745823620702dc72abb7e2adb21
```

The registry reported this separate OCI manifest digest:

```text
sha256:89f0acada0e8d3900ca8f934e453c118411a6e4511bcc881bebd6a852659afb3
```

The OCI manifest digest identifies registry metadata. It is not expected to
equal the SHA-256 checksum of the SIF file.

## Workflow overview

| Step | Action | Completion criterion |
|---:|---|---|
| 1 | Select the validated local SIF and immutable GHCR destination | Source artifact, checksum, build revision, URI, and tag are known |
| 2 | Authenticate to GHCR securely | Apptainer reports a successful login without exposing the token |
| 3 | Upload the SIF | `apptainer push` completes successfully |
| 4 | Download and verify the registry copy | Downloaded SIF checksum equals the original checksum |
| 5 | Run the embedded smoke test | `apptainer test` exits with status `0` |
| 6 | Make the GHCR package public | Package is public and can be pulled without authentication |
| 7 | Update the central Snakemake configuration | `config/config.yaml` contains the public `oras://` URI |
| 8 | Run the production DAG dry run | Snakemake constructs all 33 jobs and exits with status `0` |
| 9 | Run local and SLURM functional tests | Both executions pass and output hashes match the accepted hashes |
| 10 | Review, synchronize, and document | Diff is reviewed; related configurations and documentation are updated when the URI is final |

## Prerequisites

- Run commands from the repository root.
- Use the `apptainer` Conda environment for Apptainer commands.
- Use the `snakemake` Conda environment for workflow commands.
- Use a GitHub personal access token (classic) with `write:packages` to upload.
- Never place a token directly in a command, command-line argument, script, or
  documentation.
- Confirm that the package is intended to be permanently public before
  changing its visibility. GitHub does not permit a public package to be made
  private again.

## Step 1: select and verify the artifact

The migrated artifact was:

```bash
SIF="test-results/containerization/sm_python315/runs/61614d67fe72-v2-20261106T083905Z/artifacts/sm_python315-v2-61614d67fe72.sif"
GHCR_URI="oras://ghcr.io/brama108/vironext/sm-python315:v2-61614d67fe72"

ls -lh "$SIF"
sha256sum "$SIF"
```

Expected SIF checksum:

```text
196038b488346402b660836bbb2238e500379745823620702dc72abb7e2adb21
```

The embedded build revision was
`61614d67fe72c0d8bcd2398bd8950e301bed00fb`, and the image version was `v2`.

Check the container-controller status before publication:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/sm_python315/pipeline.yaml \
  status
```

At the time of this migration, the controller reported `review-required`,
although the human-review rows in `containers/sm_python315/VALIDATION.md` were
recorded as approved. The installed controller did not provide a `commit` or
release-finalization command. Preserve this discrepancy as an explicit release
caveat until the controller workflow is corrected.

## Step 2: authenticate securely

Create a GitHub personal access token (classic) with `write:packages`. Read it
silently into a temporary shell variable and pass it over standard input:

```bash
read -rsp "GHCR token: " GHCR_PAT
echo
printf '%s\n' "$GHCR_PAT" |
  conda run --no-capture-output -n apptainer \
    apptainer registry login \
    --username brama108 \
    --password-stdin \
    oras://ghcr.io
unset GHCR_PAT
```

Do not use an interactive password prompt through `conda run`; it may fail
with `failed to read password: input/output error`. If a token is accidentally
pasted into the shell after such a failure, revoke it immediately, remove it
from shell history, and create a new token.

## Step 3: upload the SIF

```bash
conda run --no-capture-output -n apptainer \
  apptainer push \
  "$SIF" \
  "$GHCR_URI"
```

Do not overwrite this tag with different content. Use a new immutable tag for
a rebuilt image.

## Step 4: pull and verify the registry copy

Pull into a new temporary directory so the downloaded artifact cannot be
confused with the source SIF:

```bash
VERIFY_DIR="$(mktemp -d /tmp/sm-python315-ghcr.XXXXXX)"

conda run --no-capture-output -n apptainer \
  apptainer pull \
  "$VERIFY_DIR/sm_python315-v2-61614d67fe72.sif" \
  "$GHCR_URI"

sha256sum "$VERIFY_DIR/sm_python315-v2-61614d67fe72.sif"
```

The downloaded SIF must have the same checksum as the source SIF:

```text
196038b488346402b660836bbb2238e500379745823620702dc72abb7e2adb21
```

## Step 5: run the embedded smoke test

```bash
conda run --no-capture-output -n apptainer \
  apptainer test \
  "$VERIFY_DIR/sm_python315-v2-61614d67fe72.sif"

echo $?
```

The completed migration produced:

```text
Python reporting smoke test passed: {'numpy': '2.5.4', 'pandas': '3.0.6', 'plotly': '5.24.1', 'kaleido': '0.2.1'}
```

The exit status was `0`.

## Step 6: make the package public and test anonymously

New packages are private by default. In GitHub, open the package under the
`brama108` account, open **Package settings**, and change its visibility to
**Public**. Confirm this irreversible visibility change only after verifying
the uploaded artifact.

Log out locally:

```bash
conda run --no-capture-output -n apptainer \
  apptainer registry logout oras://ghcr.io
```

Then perform a fresh anonymous pull:

```bash
ANON_DIR="$(mktemp -d /tmp/sm-python315-anonymous.XXXXXX)"

conda run --no-capture-output -n apptainer \
  apptainer pull \
  "$ANON_DIR/sm_python315-v2-61614d67fe72.sif" \
  "$GHCR_URI"

sha256sum "$ANON_DIR/sm_python315-v2-61614d67fe72.sif"
```

Anonymous download must succeed and produce the accepted SIF checksum.

## Step 7: update the central workflow configuration

Replace the local SIF path in `config/config.yaml` with the registry URI:

```yaml
containers:
  sm_python315: "oras://ghcr.io/brama108/vironext/sm-python315:v2-61614d67fe72"
```

Verify the saved mapping:

```bash
sed -n '5,12p' config/config.yaml
```

Do not duplicate the URI in production rule files. The 16 integrated rules
already read `config["containers"]["sm_python315"]`.

## Step 8: run the production DAG dry run

Use the existing integration fixture and production target:

```bash
conda run --no-capture-output -n snakemake \
  snakemake \
  --snakefile "$PWD/workflow/Snakefile" \
  --directory "$PWD/test-results/containerization/sm_python315/runs/61614d67fe72-v2-20261106T083905Z/integration-dryrun" \
  --dry-run \
  quality_metrics/container_dryrun.txt

echo $?
```

The completed dry run constructed 33 jobs and exited with status `0`.

## Step 9: run local and SLURM functional tests

The standalone fixture expects a top-level `container` configuration value and
does not load `config/config.yaml`. Therefore, pass the same URI explicitly to
the fixture. Confirm that it matches the central mapping before running.

### Local execution

```bash
REGISTRY_TEST_DIR="$(mktemp -d /tmp/sm-python315-runtime.XXXXXX)"
mkdir -p "$REGISTRY_TEST_DIR/work" "$REGISTRY_TEST_DIR/results"

conda run --no-capture-output -n snakemake \
  snakemake \
  --snakefile "$PWD/tests/container/sm_python315/Snakefile" \
  --directory "$REGISTRY_TEST_DIR/work" \
  --software-deployment-method apptainer \
  --apptainer-args "--bind $PWD:$PWD,$REGISTRY_TEST_DIR:$REGISTRY_TEST_DIR --cleanenv" \
  --cores 2 \
  --config \
    resultdir="$REGISTRY_TEST_DIR/results" \
    container="$GHCR_URI"

echo $?

sha256sum \
  "$REGISTRY_TEST_DIR/results/quality_metrics/micop_low_complex_formattted_headers.txt" \
  "$REGISTRY_TEST_DIR/results/quality_metrics/micop_low_complex_formattted_headers.jpg"
```

### SLURM execution

Use shared storage for the SLURM work and result directories:

```bash
SLURM_TEST_DIR="$PWD/test-results/containerization/sm_python315/ghcr-slurm-$(date +%Y%m%dT%H%M%S)"
mkdir -p "$SLURM_TEST_DIR/work" "$SLURM_TEST_DIR/results"

conda run --no-capture-output -n snakemake \
  snakemake \
  --snakefile "$PWD/tests/container/sm_python315/Snakefile" \
  --directory "$SLURM_TEST_DIR/work" \
  --profile "$PWD/profiles/apptainer-slurm" \
  --apptainer-args "--bind $PWD:$PWD,$SLURM_TEST_DIR:$SLURM_TEST_DIR --cleanenv" \
  --config \
    resultdir="$SLURM_TEST_DIR/results" \
    container="$GHCR_URI"

echo $?

sha256sum \
  "$SLURM_TEST_DIR/results/quality_metrics/micop_low_complex_formattted_headers.txt" \
  "$SLURM_TEST_DIR/results/quality_metrics/micop_low_complex_formattted_headers.jpg"
```

Both executions completed with status `0`. Their accepted output hashes were:

```text
0ba076b2e27dcf9d9721cf7bbb4bde3f2ea0b48c85515f606a7a36718f250aa5  micop_low_complex_formattted_headers.txt
74ff40529a71b17c3f1d98403ec9019a85eca315db4de2994574a64b828dffa7  micop_low_complex_formattted_headers.jpg
```

## Step 10: review and deferred follow-up

Review the configuration change without committing it automatically:

```bash
git diff -- config/config.yaml
```

The following work was deliberately deferred because the final GHCR path may
still change:

1. Add the final `containers.sm_python315` URI to `config/config.yaml`.
2. Link the GHCR package to the `brama108/vironext` GitHub repository.
3. Update the comment in `config/config.yaml` that still describes images as
   being on shared storage.
4. Search all active configurations for stale local `.sif` paths.
5. Repeat the production dry run after synchronizing configurations.
6. Decide whether to retain the generated GHCR SLURM directory as evidence or
   remove it as temporary test output.
7. Resolve the controller's remaining `review-required` state.

Do not commit, push, or delete generated validation evidence without an
explicit maintainer decision.
