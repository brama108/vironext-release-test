# Stage 15: publish and verify the approved SIF

## Intended Use

Publish the exact human-approved GitLab SIF to its deterministic GHCR URI and
verify that the downloaded registry artifact has identical bytes.

## Usage

Authenticate Apptainer interactively to GHCR without putting the token in
shell history. Enter a GitHub personal access token with `write:packages` when
Apptainer asks for the password:

```bash
release_tool=sm_samtools

conda run --no-capture-output -n apptainer \
  apptainer registry login \
  --username brama108 \
  oras://ghcr.io
```

Then run the controller from the repository root:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config "containers/${release_tool}/pipeline.yaml" \
  publish --yes
```

## Workflow

The command requires `review-required` state and explicit `--yes`
confirmation. It verifies the retained local SIF against its recorded SHA-256,
uses `conda_env` unchanged as the GHCR image name, and creates the tag from
`image_version` plus the first 12 characters of the full GitLab
`build_input_commit`. It uploads without rebuilding, pulls the published SIF
into a temporary directory, and verifies the same SHA-256.

The command records the public URI, verified checksum, and publication time in
state before advancing to `published`. This does not mean that the source
release is deployed: deployment is complete only after the GitLab release job
has pushed and verified the corresponding GitHub snapshot and tag. Never reuse
the generated registry tag for different content.

## Commit the remaining release integration

After publication succeeds, review and commit the version-controlled changes
that remain from `integrate --apply`. These normally include the public
registry mapping in both central configuration files and the `container:`
directives in the affected Snakemake rule files. Inspect the complete diff and
check whitespace before staging anything:

```bash
conda run --no-capture-output -n git git status --short
conda run --no-capture-output -n git git diff --check
conda run --no-capture-output -n git git diff -- \
  config/config.yaml \
  workflow/rules
```

Stage only the reviewed configuration and Snakemake rule files rather than
using `git add -A` or staging the entire repository:

```bash
conda run --no-capture-output -n git git add -- \
  config/config.yaml \
  workflow/rules/*.smk

conda run --no-capture-output -n git git diff --cached --check
conda run --no-capture-output -n git git diff --cached
conda run --no-capture-output -n git git commit \
  -m "Integrate ${release_tool} public container"
```

Add any other intentional, reviewed release file explicitly when applicable.
Do not commit `test-results/`, `state.json`, SIF artifacts, scanner output,
logs, Cline working data, credentials, or registry tokens. The human-completed
validation documents should already have been committed in Stage 14. Complete
this integration commit before creating the ViroNEXT release tag and running
the GitHub snapshot job.
