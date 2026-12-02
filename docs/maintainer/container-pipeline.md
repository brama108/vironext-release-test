# Container pipeline stages

## Intended use

This document is the single operational overview of every implemented
per-container pipeline stage. Repository maintainers use it to take one
`containers/<tool>/pipeline.yaml` from initial validation through build,
testing, scanning, integration, documentation, and human release review.

The controller processes one container at a time. Replace `<tool>` in the
examples with a directory such as `sm_bedtools` or `sm_python315`.

## Command form

Run every stage from the repository root:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  <command>
```

`--no-capture-output` is optional, but it displays long-running output directly
in the terminal.

## Lifecycle at a glance

```text
(not started: resolve-branch selects the configuration from the CI branch name)
    |
    v
not started
    |
    v
prepare -> state = prepared
    |
    +-> first freeze -> state = prepared + generated inputs awaiting review
    |       |
    |       v
    |   freeze-finalize -> reviewed local commit
    |       |
    +-> second freeze -> state = frozen
            |
            v
          build -> state = built
            |
            v
           test -> state = functionally-validated
            |
            v
           scan -> state = scanned
            |
            +-> integrate-preview -> no state change
            +-> integrate --apply -> integration recorded; state remains scanned
            |
            v
         document -> state = review-required
            |
            v
       independent human review and release decision
            |
            v
       verify-review -> verified against the retained state
```

`validate`, `status`, and `resolve-branch` are read-only and may be used at any
point. Cleanup is an explicit reset operation and is not part of normal forward
progression.

## Recommended complete sequence

```text
validate
-> status
-> prepare
-> edit and review generated templates and smoke test
-> first freeze
-> manual input review
-> freeze-finalize preview
-> freeze-finalize --commit --yes
-> second freeze
-> build
-> test
-> scan
-> integrate-preview
-> integrate --apply
-> document
-> independent human review
-> release decision
-> verify-review (pre-publish gate)
-> publish --yes
```

## GitLab CI orchestration

The same sequence can be run as a GitLab pipeline. The pipeline is fully
automated except for one manual gate and the final `container_publish` job.

### Starting the pipeline

1. Create a feature branch named `feat/containerize-<environment-substring>`,
   where `<environment-substring>` is matched case-insensitively as a
   substring of a `conda_env` value in `containers/*/pipeline.yaml`. For
   example, `feat/containerize-kaiju` selects the configuration whose
   `conda_env` contains `kaiju` (such as `sm_kaiju`).
2. In GitLab, select **Build > Pipelines > New pipeline** on that branch. The
   pipeline must be started manually from the web UI (`CI_PIPELINE_SOURCE ==
   "web"`). A final `_N` retry suffix on the branch name (for example
   `feat/containerize-kaiju_2`) is stripped before matching, so a failed run
   can be retried without renaming the environment.

Container jobs run only when **all** of the following hold: the pipeline was
started from the web UI, the commit is on a `feat/containerize-*` branch, and
the commit is not a tag. Normal pushes, merge-request pipelines, and tag
pipelines skip every container job; the tag-based `release_to_github` job is
governed by its own rules and is unchanged.

### Job chain

`container_setup` runs the `resolve-branch` subcommand with the current branch
name. It requires that **exactly one** `containers/<tool>/pipeline.yaml`
matches; zero matches, multiple matches, malformed or duplicate configurations,
and an invalid branch name all fail the job (exit 2), listing the available or
matching `conda_env` values. On success it exports the selected relative path
as a dotenv artifact:

```text
CONTAINER_CONFIG_PATH=containers/<tool>/pipeline.yaml
```

Every later container job consumes that artifact and passes the path to the
controller as `--config "$CONTAINER_CONFIG_PATH"`. The jobs then run, in order:

```text
container_setup   -> resolve-branch, export CONTAINER_CONFIG_PATH
container_validate -> validate
container_prepare  -> prepare; fails if generated inputs are uncommitted
container_freeze   -> first freeze (expected exit 2: pending-commit)
                     -> freeze-finalize --commit --yes (path-limited commit)
                     -> .gitlab/scripts/ci_freeze_push.sh (job-token push,
                        exports FROZEN_INPUT_SHA)
                     -> second freeze (binds state to the pushed commit)
container_build    -> build --mode direct (optional --image-version)
container_test     -> test --mode direct
container_scan     -> scan --mode direct
container_integrate-> integrate-preview, integrate --apply;
                     fails if config/workflow edits are uncommitted
container_document -> document (drafts the two review documents, state =
                     review-required), then ci_review_push.sh commits and
                     pushes only those two documents and exports
                     GENERATED_REVIEW_BASE_SHA
container_publish  -> MANUAL: verify-review gate, GHCR login, publish --yes
```

All container jobs preserve `test-results/containerization/` (plus the two
review documents) as GitLab artifacts for 30 days, passing `state.json`, the
retained SIF, logs, scanner results, and review evidence to the next job.

The `container_freeze` job commits only the paths listed by the two build
manifests and pushes that single commit to the current branch with the
short-lived `CI_JOB_TOKEN`. The push helper
(`.gitlab/scripts/ci_freeze_push.sh`) uses a non-personal CI author, requires
the remote branch to be exactly at the pipeline's original commit,
authenticates through `GIT_ASKPASS` (the token never appears on a command line
or in logs), and pushes fast-forward only. It never force-pushes or rebases; a
concurrent update or rejected push fails the job. On success it exports:

```text
FROZEN_INPUT_SHA=<full 40-char commit SHA>
```

Every job after `container_freeze` (build, test, scan, integrate, document,
publish) checks out `FROZEN_INPUT_SHA` in detached mode before running, because
`build` requires repository `HEAD` to equal the frozen input commit while
GitLab otherwise checks out the pipeline's original SHA in every job.

Direct mode (`--mode direct`) is used for build, test, and scan because the
runner has no SLURM; see the direct-mode notes in the individual stage
sections.

### Manual review gate

After `container_document` pushes the two review drafts, the pipeline stops at
the manual `container_publish` job. The maintainer then:

1. Reviews the generated `containers/<tool>/VALIDATION.md` and
   `DEPENDENCY_REVIEW.md` against the retained evidence.
2. Edits **only** those two documents, commits, and pushes to the same branch.
3. Clicks **Play** on the existing pipeline's `container_publish` job.

When played, the job first runs the `verify-review` gate (read-only, before any
registry access) against the retained state. See [Pre-publish review
verification](#pre-publish-review-verification) for the seven checks. The job
fails the pipeline on the first failed check. Only after the gate passes does
the job log in to GHCR and run `publish --yes`.

### Failure and recovery

- A concurrent branch update during the freeze push (or the review-draft push)
  is detected and the push fails; CI never force-pushes or rebases. Resolve
  the conflict manually and start a new manual pipeline on the updated branch.
- A failed stage keeps its logs and evidence in the artifacts of every job
  that ran (`when: always`), so the failure can be inspected before rerunning
  or restarting the pipeline.
- Review-verification failure happens before any GHCR login or publication.
- If the registry login or publish fails, the job logs out of the registry in
  its `after_script`.
- A publish retry reuses the same immutable URI and the retained SIF digest
  recorded in state; the review commit never retags the artifact.

### Required GitLab configuration

Before the first live run, a maintainer must configure the project:

1. Enable **Settings → CI/CD → Job token permissions → Allow Git push requests
   to the repository**, and allow the initiating maintainer to push. CI pushes
   use the predefined `CI_JOB_TOKEN`, not a personal token.
2. Add `GHCR_USERNAME` as an **unprotected** CI/CD variable.
3. Add `GHCR_TOKEN` (a GitHub token with `write:packages`) as an
   **unprotected** variable that is **masked/hidden**.
4. **Disable variable expansion** for `GHCR_TOKEN`.
5. Restrict starting and playing this workflow to trusted maintainers (branch
   and CI access controls).
6. **Later (hardening follow-up):** protect the `feat/containerize-*` branches
   first, then protect both `GHCR_USERNAME` and `GHCR_TOKEN`.

### Tool setup (R8)

The `container_tool_setup` job (the first container job, same R2 trigger
rules) bootstraps every Conda environment the pipeline needs, so the runner
does not have to provide them. It:

- Downloads a pinned Micromamba binary (version and per-architecture SHA-256
  are constants in `.gitlab/scripts/ci_tool_setup.sh`) and refuses to use it
  on any checksum mismatch; the runner's own Conda installation is never
  trusted or reused.
- Resolves the per-branch `conda_env` (the `sm_*` env the build/test stages
  run in) by running the same `resolve-branch` subcommand `container_setup`
  uses. This keeps the job first in the stage order (it only needs the
  branch name, not `container_setup`'s resolved-config artifact) and fails
  the job when the branch cannot be resolved or the resolved env has no
  `workflow/envs/<conda_env>.yml` definition.
- Idempotently creates the seven environments from repository-owned, fully
  pinned definitions:
  - `container-pipeline` from `containers/environment.yml` (reused),
  - `container-scanning` from `containers/environment-scanning.yml`,
  - `apptainer` from `containers/environment-apptainer.yml`,
  - `git` from `containers/environment-git.yml`,
  - `snakemake` from `workflow/envs/snakemake.yml` (reused),
  - `cline-review` from `containers/environment-cline-review.yml`,
  - the per-branch `conda_env` from `workflow/envs/<conda_env>.yml`.

  An environment that already exists under the tool root is skipped.
- Caches the tool root by runner architecture, branch slug, and commit SHA.
  The setup job creates and saves it; every later container job restores the
  same cache read-only. Complete Conda installations are never shipped as
  ordinary artifacts.
- Exports `CI_TOOL_ENV_ROOT` / `CI_MICROMAMBA` / `CI_TOOL_ENV_NAMES` as a
  dotenv artifact. Every later container job consumes that artifact and, in
  a shared `before_script`, puts the created envs on the Conda/Micromamba
  search path (`MAMBA_ROOT_PREFIX`, `CONDA_ENVS_PATH`, and the envs' `bin`
  dirs on `PATH`). A CI-owned `conda` compatibility wrapper delegates the
  existing `conda run/list` calls to pinned Micromamba, so no runner Conda is
  required. The per-branch env name (the resolved `conda_env`) is carried
  in `CI_TOOL_ENV_NAMES`, which each dotenv-producing job re-exports so the
  full seven-env set reaches every downstream job.
- Installs **no SLURM** (direct mode only).

The unprotected-then-protect sequence is intentional: the container jobs run on
ordinary feature branches at first, so the variables must be unprotected to
reach them; both branches and variables become protected in the follow-up
step. **Unprotected** means eligible ordinary branches receive the variable.
**Masked** means GitLab attempts to hide the value in job logs; masking does
**not** prevent malicious CI code from using the token. Protected branches and
protected variables are the recommended final configuration.

`container_publish` is a protected manual job (`allow_failure: false`). It
supplies the token to `apptainer registry login --password-stdin` (never on the
command line), publishes the exact SIF received from the preceding job,
verifies the downloaded SHA-256, logs out in `after_script` on both success and
failure, and records container state as `published`. The later
`release_to_github` job remains responsible for deploying and verifying the
public source snapshot.

These settings have been implemented and unit-tested with mocked GitLab and
GHCR commands only; no live pipeline run or registry publication is implied.

## 1. `validate`

Detailed manual runbook: [Validate configuration and repository scope](container-stages/01_validate.md).

Purpose: validate the selected YAML configuration and its relationship to the
repository without changing anything.

It checks:

- configuration against `containers/pipeline.schema.yaml`;
- safe paths contained within the repository;
- tool, environment, and image identity;
- every production rule using the configured Conda environment; and
- equality between discovered rules and `integration.expected_rules`.

Run:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  validate
```

Input: `pipeline.yaml`, schema, and production rules.  
Output: terminal validation result only.  
State change: none.

### Outputs

No file is created. Validation is printed to the terminal; all inspected paths
remain below the repository containing `containers/<tool>/pipeline.yaml`.

## 2. `status`

Detailed manual runbook: [Inspect lifecycle status](container-stages/02_status.md).

Purpose: show where the selected container is in its lifecycle.

It reruns validation, then reports the image name and version, matching rules,
evidence root, configured paths and whether they exist, and the current state
from `state.json`.

Run:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  status
```

Input: configuration, repository, and optional state file.  
Output: terminal status only.  
State change: none. It may be run between any two stages.

### Outputs

No file is created. Status reads and reports the complete state path:
`test-results/containerization/<tool>/state.json`.

## `resolve-branch`

Run `resolve-branch` with any existing configuration path (the command reads
only the branch name and the `containers/` tree, but the CLI requires a
syntactically valid `--config` before dispatch):

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  resolve-branch --branch feat/containerize-<substring>
```

This command resolves a `feat/containerize-<environment-substring>` branch name
to exactly one `containers/<tool>/pipeline.yaml`. The substring is matched
case-insensitively inside the configuration's `conda_env` value; a final `_N`
retry suffix is stripped before matching. It prints the resolved path and, on
the last line of stdout, the dotenv entry
`CONTAINER_CONFIG_PATH=<relative path>` (the CI `container_setup` job writes
that line to its dotenv artifact).

The command fails with exit status 2 when the branch name has the wrong form,
no configuration matches (listing the available `conda_env` values), more than
one matches (listing the matches), or a configuration is malformed or declares
a duplicate `conda_env`.

Input: branch name and the `containers/` tree.  
Output: terminal resolution and one dotenv line.  
State change: none.

## 3. `prepare`

Detailed manual runbook: [Prepare container inputs and templates](container-stages/03_prepare.md).

Purpose: create the missing per-container scaffolding without overwriting
existing reviewed files.

It creates or records, as applicable:

- a portable source-environment record;
- installed-package and *version pinned*-pip inventories;
- fixture directories and placeholder files;
- `VALIDATION.md` and `DEPENDENCY_REVIEW.md` from their templates;
- `review-input.yaml` with conservative draft review scope;
- a deliberately failing smoke-test template when none exists; and
- the initial `prepared` state.

Run:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  prepare
```

Afterward, replace any placeholder smoke test with a real tool-specific test,
complete the fixture inputs and accepted outputs, and review the generated
records. Rerunning `prepare` in `prepared` state recreates only missing files;
it does not overwrite existing review work.

Required state: not started or `prepared`.  
Resulting state: `prepared`.

### Outputs

- `containers/<tool>/environment.yml`
- `containers/<tool>/installed-packages.txt`
- `containers/<tool>/requirements-pip.txt`
- `containers/<tool>/smoke-test.py` or the configured `.sh` path
- `containers/<tool>/VALIDATION.md`
- `containers/<tool>/DEPENDENCY_REVIEW.md`
- `containers/<tool>/review-input.yaml`
- `tests/container/<tool>/README.md`, `Snakefile`, input, expected, and config fixture paths
- `test-results/containerization/<tool>/state.json`

## 4. First `freeze`

Detailed manual runbook: [Generate frozen inputs](container-stages/04_freeze_generate.md).

Purpose: turn the reviewed source environment and fixture into deterministic
container build inputs.

It generates:

- a Linux Conda lock containing exact artifacts and hashes;
- *hash-pinned* pip requirements;
- the Apptainer definition file;
- `BUILD_INPUT_SHA256SUMS`; and
- the fixture `SHA256SUMS` manifest.

Run:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  freeze
```

The first freeze normally exits with status 2 and reports `pending-commit`.
This is the intentional review gate: generated or changed inputs have not yet
been reviewed and committed. It is not a dependency-generation failure.

Required state: `prepared`.  
Resulting state: still `prepared`.

### Outputs

- `containers/<tool>/environment.conda-linux-64.lock.txt`
- `containers/<tool>/requirements-pip.txt` (updated with hashes when required)
- `containers/<tool>/<tool>.def`
- `containers/<tool>/BUILD_INPUT_SHA256SUMS`
- `tests/container/<tool>/SHA256SUMS`

## 5. Manual freeze review

Detailed manual runbook: [Review generated freeze inputs](container-stages/05_freeze_review.md).

Before committing, inspect at least:

- the exact Conda lock and pip hashes;
- the generated definition and its labels;
- smoke-test behavior;
- fixture inputs and accepted outputs;
- both SHA-256 manifests;
- dependency versions and channels; and
- the complete staged diff.

Verify the manifests directly:

```bash
sha256sum --check containers/<tool>/BUILD_INPUT_SHA256SUMS
cd tests/container/<tool>
sha256sum --check SHA256SUMS
cd ../../..
```

Do not stage caches, SIFs, Slurm output, unrelated working-tree changes, or
ordinary result directories.

### Outputs

No generated file or state transition is added. The output is the documented
human conclusion that the files listed in both manifests are acceptable or
must be corrected.

## 6. `freeze-finalize`

Detailed manual runbook: [Stage and commit reviewed inputs](container-stages/06_freeze_finalize.md).

Purpose: help create the required local build-input commit while preserving the
human review gate.

First run the preview:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  freeze-finalize
```

The command stages only manifest-listed inputs and displays their staged diff.
It does not create a commit without both authorization flags. After reviewing
the displayed diff, create the local commit:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  freeze-finalize --commit --yes
```

The command never pushes. Unrelated working-tree or staged changes are excluded
from its path-limited commit. The CI `container_freeze` job uses the same
command (with `--commit --yes`) and then pushes that single commit with the
`CI_JOB_TOKEN` via `.gitlab/scripts/ci_freeze_push.sh`.

Required state: `prepared`, with generated freeze files.  
Resulting state: still `prepared`; a local Git commit now contains the inputs.

### Outputs

No new repository file is generated. The output is one local Git commit
containing only paths listed by `containers/<tool>/BUILD_INPUT_SHA256SUMS`,
`tests/container/<tool>/SHA256SUMS`, and the two manifest files themselves.

## 7. Second `freeze`

Detailed manual runbook: [Bind frozen inputs to Git](container-stages/07_freeze_bind.md).

Purpose: bind the reviewed build inputs to their committed Git identity.

Run the same command again:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  freeze
```

This invocation verifies that all manifest-listed inputs are committed and
unchanged. It records the full commit SHA as `build_input_commit` in
`state.json`. That SHA is supplied to the Apptainer definition as
`org.opencontainers.image.revision` during the build.

Required state: `prepared`, with clean committed inputs.  
Resulting state: `frozen`.

### Outputs

- updated `test-results/containerization/<tool>/state.json`
  - `build_input_commit`, `build_manifest`, `fixture_manifest`, and `frozen_at`
  fields inside that state file

### [ OPTIONAL: LOOP - STEP 8-11]
```bash
for stage in build test scan integrate-preview; do
  conda run --no-capture-output -n container-pipeline \
    containers/container-pipeline \
    --config "$CONTAINER_CONFIG" \
    "$stage" || break
done
```

## 8. `build`

Detailed manual runbook: [Build and validate the SIF](container-stages/08_build.md).

Purpose: build, test, and independently validate the container artifact through
Slurm.

Before submission, it requires:

- `frozen` state;
- valid build-input and fixture manifests; and
- repository `HEAD` equal to `build_input_commit`.

Run:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  build
```

Add `--mode direct` on a host without SLURM (the CI `container_build` job uses
it): the same job body runs under Bash instead of through `sbatch`, with the
combined output in `evidence/direct-build.log`.

Add `--image-version <version>` to override the configured `image_version` for
this build. The value is validated against the same pattern as the configured
value (`^v[1-9][0-9]*$`) and is frozen into state; `publish` reuses it, so a
later value cannot retag the tested artifact. When omitted, the configured
value is used. In CI, the optional `IMAGE_VERSION` pipeline UI variable is
passed as `--image-version` when set.

The Slurm job builds a sandbox, tests it, converts it to a SIF, tests the SIF,
and records inspection data, package inventory, build-host information, logs,
size, and SHA-256. The controller recalculates the checksum and confirms that
the embedded revision equals the frozen commit.

Outputs are retained under:

```text
test-results/containerization/<tool>/runs/<run-id>/
├── artifacts/
├── build/
└── evidence/
```

Required state: `frozen`.  
Resulting state: `built` after complete success; failed builds remain `frozen`.

### Outputs

- `test-results/containerization/<tool>/runs/<run-id>/artifacts/<image>-<version>-<commit>.sif`
- `test-results/containerization/<tool>/runs/<run-id>/build/build-container.sbatch`
- `test-results/containerization/<tool>/runs/<run-id>/evidence/<image>-<version>-<commit>.sif.inspect.json`
- `test-results/containerization/<tool>/runs/<run-id>/evidence/<image>-<version>-<commit>.sif.embedded.def`
- `test-results/containerization/<tool>/runs/<run-id>/evidence/<image>-<version>-<commit>.sif.packages.txt`
- `test-results/containerization/<tool>/runs/<run-id>/evidence/<image>-<version>-<commit>.sif.sha256`
- `test-results/containerization/<tool>/runs/<run-id>/evidence/<image>-<version>-<commit>.sif.stat.txt`
- build logs, host, OS, architecture, Apptainer version, and artifact-stat files
  below `test-results/containerization/<tool>/runs/<run-id>/evidence/`
- updated `test-results/containerization/<tool>/state.json`

## 9. `test`

Detailed manual runbook: [Reproduce functional validation](container-stages/09_test.md).

Purpose: demonstrate that the accepted fixture behaves identically in all
supported execution modes.

It runs:

1. the reference Conda environment;
2. the local SIF; and
3. the SIF through the Slurm profile.

Exact output-content hashes must match the accepted fixture baseline.

Run:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  test
```

Add `--mode direct` on a host without SLURM (the CI `container_test` job uses
it). In direct mode the `conda` fixture runs without the SLURM profile,
`local-sif` runs unchanged, and `slurm-sif` is omitted; the omission is
recorded in the run's functional evidence file.

Required state: `built`.  
Resulting state: `functionally-validated`; failures remain `built`.

### Outputs

- `test-results/containerization/<tool>/runs/<run-id>/functional/conda/`
- `test-results/containerization/<tool>/runs/<run-id>/functional/local-sif/`
- `test-results/containerization/<tool>/runs/<run-id>/functional/slurm-sif/`
- `test-results/containerization/<tool>/runs/<run-id>/functional/*.log`
- `test-results/containerization/<tool>/runs/<run-id>/functional/functional-validation.json`
- `test-results/containerization/<tool>/runs/<run-id>/evidence/snakemake-version.txt`
- updated `test-results/containerization/<tool>/state.json`

## 10. `scan`

Detailed manual runbook: [Generate and review scan evidence](container-stages/10_scan.md).

Purpose: generate security evidence, not make a security decision.

A Slurm job unpacks the accepted SIF into node-local scratch and creates:

- a CycloneDX SBOM with Syft;
- a Trivy report;
- a Grype report;
- scanner-version records; and
- the Slurm log.

Run:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  scan
```

Successful scanner execution means that valid reports exist. It does not mean
that vulnerabilities, licences, exceptions, or release risk are approved.

Required state: `functionally-validated`.  
Resulting state: `scanned`.

### Outputs

- `test-results/containerization/<tool>/runs/<run-id>/security/scan-container.sbatch`
- `test-results/containerization/<tool>/runs/<run-id>/security/slurm-scan.log`
  (default mode); in direct mode the same body runs under Bash and combined
  output goes to `security/direct-scan.log`
- `test-results/containerization/<tool>/runs/<run-id>/security/sbom.cdx.json`
- `test-results/containerization/<tool>/runs/<run-id>/security/trivy.json`
- `test-results/containerization/<tool>/runs/<run-id>/security/grype.json`
- `test-results/containerization/<tool>/runs/<run-id>/security/syft-version.txt`
- `test-results/containerization/<tool>/runs/<run-id>/security/trivy-version.txt`
- `test-results/containerization/<tool>/runs/<run-id>/security/grype-version.txt`
- updated `test-results/containerization/<tool>/state.json`

## 11. `integrate-preview`

Detailed manual runbook: [Preview workflow integration](container-stages/11_integrate_preview.md).

Purpose: preview the workflow edits needed to use the reviewed SIF through its
deterministically generated public GHCR reference without changing repository
files.

It verifies that the affected rule set exactly matches
`integration.expected_rules` and displays the proposed central container
mapping and production-rule changes. If that container key already names an
older container reference, the preview reports an `update`; it does not modify
the file. The URI uses `conda_env` unchanged as the image name and tags it with
`image_version` plus the first 12 characters of the full GitLab
`build_input_commit`.

Run:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  integrate-preview
```

Required state: `scanned` or `review-required`.  
State change: none.

### Outputs

No file is created. Proposed edits and the complete affected-rule list are
printed to the terminal.

## 12. `integrate --apply`

Detailed manual runbook: [Apply and validate workflow integration](container-stages/12_integrate_apply.md).

Purpose: apply the reviewed workflow integration and verify the production DAG.

For an existing container key, this replaces only its quoted container
reference with the generated `oras://ghcr.io/...` URI. The local validated SIF
remains in pipeline state and evidence; it is never written to the production
configuration. The stage preserves unrelated configuration, formatting, and
comments.

Preview once more by omitting `--apply`, if desired. Apply only after reviewing
the proposed changes:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  integrate --apply
```

The stage preserves each `conda:` directive as a rollback path, adds the
container mapping/directives, and runs the configured Snakemake production
dry-run. Integration success is not release approval.

Required state: `scanned` or `review-required`.  
Resulting state: lifecycle stage is unchanged; integration facts are added to
the state record.

### Outputs

- `config/config.yaml` container mapping
- affected `workflow/rules/*.smk` files
- `test-results/containerization/<tool>/runs/<run-id>/integration-dryrun/fastqs/container_dryrun_R1_001.fastq.gz`
- `test-results/containerization/<tool>/runs/<run-id>/integration-dryrun/production-dry-run.log`
- updated `test-results/containerization/<tool>/state.json`

## 13. `document`

Detailed manual runbook: [Generate review-document drafts](container-stages/13_document.md).

Purpose: create an evidence-backed draft of the two review documents.

Python first extracts deterministic facts from the retained build, test, scan,
integration, configuration, and state evidence. Local Cline/Qwen may then fill
the remaining narrative fields in:

- `containers/<tool>/VALIDATION.md`; and
- `containers/<tool>/DEPENDENCY_REVIEW.md`.

Run:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  document
```

Cline may prepare commands, hashes, evidence references, preliminary
interpretations, and automated results. It may not claim that a human executed
a command, impersonate a reviewer, approve the release, accept vulnerabilities
or licences, or replace an independent human decision. Unsupported decisions
remain visibly marked `REVIEW REQUIRED`.

The command streams Cline events to the terminal, restricts edits to the two
review documents, validates their structure and evidence integrity, and shows
the Git diff. It never commits or pushes.

Required state: `scanned`.  
Resulting state: `review-required` after successful draft generation.

### Outputs

- updated `containers/<tool>/VALIDATION.md`
- updated `containers/<tool>/DEPENDENCY_REVIEW.md`
- `test-results/containerization/<tool>/runs/<run-id>/review/evidence-manifest.json`
- `test-results/containerization/<tool>/runs/<run-id>/review/evidence-summary.json`
- `test-results/containerization/<tool>/runs/<run-id>/review/cline-instructions.md`
- `test-results/containerization/<tool>/runs/<run-id>/review/cline-output.ndjson`
- isolated Cline data below `test-results/containerization/<tool>/runs/<run-id>/review/cline-data/`
- updated `test-results/containerization/<tool>/state.json`

## 14. Independent human review

Detailed manual runbook: [Perform the independent human review](container-stages/14_human_review.md).

This is a mandatory manual gate, not a controller command. The reviewer must
cross-check the Markdown claims against the retained evidence, inspect security
findings and dependency/licence issues, confirm exceptions and operational
plans, and record their own name, date, results, comments, and release decision.

Permitted decisions and statuses are listed in the generated templates. The
reviewer—not Cline—changes `human review pending` to the appropriate approved,
approved-with-exceptions, or rejected decision.

Commit the completed evidence documents according to the project release
policy. Keep `Validation-record commit` set to `pending` in that first commit,
then record its full SHA in `VALIDATION.md` in a separate follow-up commit. Do
not silently amend or force-push a previously reviewed record. The detailed
commands are provided in the linked Stage 14 runbook.

After completing the human review, create the first validation-record commit
while its self-reference is still `pending`:

```bash

# after manual reviews did not lead to any objections approve the VALIDATION.md
human_tool=sm_bedgraphtobigwig

sed  -i "s/\*\*HUMAN ACTION REQUIRED\*\* | \*\*gitlab-runner\*\* | \*\*pending\*\* | \*\*human review pending\*\*/\*\*passed\*\* | \*\*brama\*\* | \*\*$(date +"%Y-%m-%d")\*\* | \*\*approved\*\*/g" containers/${human_tool}/VALIDATION.md
sed  -i "s/gitlab-runner/brama/g" containers/${human_tool}/VALIDATION.md
sed  -i "s/| human confirmation pending |/| accepted |/g" containers/${human_tool}/VALIDATION.md
sed  -i "s/| open |/| accepted |/g" containers/${human_tool}/VALIDATION.md


conda run --no-capture-output -n git git add -- \
  "containers/${human_tool}/VALIDATION.md" \
  "containers/${human_tool}/DEPENDENCY_REVIEW.md"
conda run --no-capture-output -n git git commit \
  -m "Add ${human_tool} container validation records"
```

Obtain that commit's full SHA, replace `pending` in the
`Validation-record commit` field, and commit the reference separately:

```bash
validation_commit="$(conda run -n git git rev-parse HEAD)"
printf '%s\n' "${validation_commit}"

conda run --no-capture-output -n git git add -- \
  "containers/${human_tool}/VALIDATION.md"
conda run --no-capture-output -n git git commit \
  -m "Record ${human_tool} validation commit"
conda run --no-capture-output -n git git push
```

### Outputs

- human-completed `containers/<tool>/VALIDATION.md`
- human-completed `containers/<tool>/DEPENDENCY_REVIEW.md`
- a subsequent evidence commit containing those completed documents

### Pre-publish review verification

In the CI workflow the `container_publish` job runs the `verify-review`
subcommand before any registry access:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config "$CONTAINER_CONFIG" \
  verify-review \
    --base-sha "$GENERATED_REVIEW_BASE_SHA" \
    --latest-sha "$LATEST_REVIEW_SHA"
```

`--base-sha` is the full 40-character SHA the CI document job pushed before
the human review (the `GENERATED_REVIEW_BASE_SHA` dotenv artifact);
`--latest-sha` is the full SHA the publish job fetches from the remote branch
after the maintainer's review push. Both arguments are required and must exist
in the repository.

`verify-review` runs seven checks in order and fails on the first rejection
(exit 2, naming the failed check):

1. The latest commit is a **strict descendant** of the base (a merge-base and
   rev-list check; equality or divergence is rejected).
2. The base-to-latest diff changes **exactly** the two review documents of the
   selected container — `containers/<tool>/VALIDATION.md` and
   `containers/<tool>/DEPENDENCY_REVIEW.md` — and nothing else.
3. At least **one** of the two review documents actually changed.
4. The review documents are extracted from the reviewed commit with
   path-limited `git show` only (never a broad checkout).
5. The documents' recorded **build commit, run ID, SIF path, and SHA-256**
   match the retained state exactly.
6. No **template placeholders** (`{{...}}`) remain in the documents.
7. The consolidated review table contains **explicit human decisions**
   (such as "approved" or "approved with exceptions"); pending or blank
   decisions are rejected. An explicit "reject" also fails the gate.

Only when every check passes does the CI job log in to GHCR and run
`publish --yes`. Running `verify-review` without `--yes` stays read-only;
adding `--yes` publishes the retained SIF immediately after verification.

Required state: `review-required`.  
Resulting state: unchanged (verification only) or `published` (with `--yes`).

## 15. `publish --yes`

Detailed manual runbook: [Publish and verify the approved SIF](container-stages/15_publish.md).

Purpose: publish the exact retained and reviewed GitLab SIF at its generated
GHCR URI. Run this only after the independent human review has approved the
artifact and after authenticating Apptainer to GHCR without exposing a token
(`apptainer registry login --password-stdin` reads the token from standard
input; it must never appear on the command line).

The image version used for the tag is the value recorded in state at build
time (the configured `image_version` or the validated `--image-version`
override), so publishing a second time — or after a later attempt to build a
different version — reuses the same immutable URI; a later value cannot retag
the tested artifact.

```bash
release_tool=sm_samtools

conda run --no-capture-output -n apptainer \
  apptainer registry login \
  --username brama108 \
  oras://ghcr.io

conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config "containers/${release_tool}/pipeline.yaml" \
  publish --yes
```

After publication succeeds, review and selectively commit the remaining
version-controlled integration changes, especially `config/config.yaml` and
the affected `workflow/rules/*.smk` files:

```bash
conda run --no-capture-output -n git git status --short
conda run --no-capture-output -n git git diff --check
conda run --no-capture-output -n git git diff -- \
  config/config.yaml \
  workflow/rules
```

After reviewing the complete diff, stage the configuration files and the
reviewed Snakemake rule changes:

```bash
conda run --no-capture-output -n git git add -- \
  config/config.yaml \
  workflow/rules/*.smk

conda run --no-capture-output -n git git diff --cached --check
conda run --no-capture-output -n git git diff --cached
conda run --no-capture-output -n git git commit \
  -m "Integrate ${release_tool} public container"

conda run --no-capture-output -n git git push
```

Never use `git add -A` for this step, and do not commit `test-results/`, SIFs,
logs, scanner output, Cline working data, credentials, registry tokens, or
`state.json`. Create the ViroNEXT release tag only after this integration
commit is present.

The command requires `review-required` state and explicit `--yes`
confirmation. It verifies the retained SIF against the recorded SHA-256,
uploads that file without rebuilding it, pulls it into temporary storage, and
requires the downloaded SHA-256 to match. The generated image component equals
`conda_env` without name conversion. The tag is
`<image_version>-<first-12-build-input-commit-characters>`; the full commit
remains embedded in the SIF and recorded in state.

Successful verification advances the container state to `published` and
records the URI, checksum, and publication time. It does not advance to
`deployed`: that release-level result belongs to the later GitLab job that
pushes and verifies the public GitHub snapshot. Registry tags are treated as
immutable: never run this command for a tag that already identifies different
content.

## Human review versus optional independent reproduction

The pipeline has already performed the expensive build, three-mode functional
test, and security scan. A normal human review verifies the retained manifests,
checksums, labels, logs, comparisons, and scanner reports. It does **not**
require another build, three new functional executions, or another scan.

The commands below support independent reproduction, troubleshooting, missing
or contradictory evidence, registry verification, and policies that explicitly
require a second execution. The optional reruns are labelled accordingly. They
use `sm_python315` as a concrete example. Change only `repro_tool` and
`repro_config` for another container.

Run the setup block from the repository root. It reads the recorded commit, run
ID, and SIF path instead of asking the reviewer to copy them manually:

```bash
repro_tool=sm_python315
repro_config="containers/${repro_tool}/pipeline.yaml"
repro_state="test-results/containerization/${repro_tool}/state.json"
repro_commit="$(conda run -n container-pipeline python -c \
  'import json,sys; print(json.load(open(sys.argv[1]))["build_input_commit"])' \
  "${repro_state}")"
repro_run_id="$(conda run -n container-pipeline python -c \
  'import json,sys; print(json.load(open(sys.argv[1]))["run_id"])' \
  "${repro_state}")"
repro_sif="$(conda run -n container-pipeline python -c \
  'import json,sys; print(json.load(open(sys.argv[1]))["sif_path"])' \
  "${repro_state}")"
repro_run="test-results/containerization/${repro_tool}/runs/${repro_run_id}"
printf 'Commit: %s\nRun: %s\nSIF: %s\n' \
  "${repro_commit}" "${repro_run}" "${repro_sif}"
```

### Recheck frozen inputs and Git identity

```bash
sha256sum --check "containers/${repro_tool}/BUILD_INPUT_SHA256SUMS"
sha256sum --check "tests/container/${repro_tool}/SHA256SUMS"
conda run --no-capture-output -n git git show --stat "${repro_commit}"
conda run --no-capture-output -n git git status --short
```

The manifest commands must report `OK`. Review `git show` to confirm that the
commit contains the intended definition, lock, requirements, smoke test, and
fixture inputs. A nonempty `git status` is not automatically a failure, but the
reviewer must confirm that no manifest-controlled path has changed.

### Recheck the retained SIF

```bash
sha256sum "${repro_sif}"
cat "${repro_run}/evidence/$(basename "${repro_sif}").sha256"
conda run --no-capture-output -n apptainer \
  apptainer inspect --json "${repro_sif}"
conda run --no-capture-output -n apptainer \
  apptainer inspect --deffile "${repro_sif}"
conda run --no-capture-output -n apptainer \
  apptainer test "${repro_sif}"
```

Confirm that the calculated SIF SHA-256 equals the retained checksum and that
`org.opencontainers.image.revision` in the inspection output equals
`${repro_commit}`. Also inspect the source, title, and independent container
version labels.

### Optional: rebuild from the frozen definition

This is not required for routine human review. Use it when build evidence or
artifact integrity is doubtful, inputs changed, a failure is being diagnosed,
or policy requires an independent rebuild.

Use a new temporary output path so the reviewed SIF is never overwritten:

```bash
repro_tmp="$(mktemp -d /tmp/vironext-reproduction.XXXXXX)"
(
  cd "containers/${repro_tool}"
  conda run --no-capture-output -n apptainer apptainer build \
    --build-arg BUILD_INPUT_COMMIT="${repro_commit}" \
    "${repro_tmp}/${repro_tool}-rebuilt.sif" \
    "${repro_tool}.def"
)
conda run --no-capture-output -n apptainer \
  apptainer test "${repro_tmp}/${repro_tool}-rebuilt.sif"
conda run --no-capture-output -n apptainer \
  apptainer inspect --json "${repro_tmp}/${repro_tool}-rebuilt.sif"
```

The rebuilt image must have the same inputs, labels, installed packages, and
behavior. Its complete SIF SHA-256 is not guaranteed to equal the original,
because container creation can include timestamps or compression metadata. To
verify byte identity, pull the already published artifact and compare its
checksum instead of relying on an independent rebuild.

### Optional: repeat the three functional executions

This is not required when the retained Conda, local-SIF, and Slurm-SIF logs and
`functional-validation.json` are complete and consistent. Repeat it for missing
or contradictory evidence, changed fixtures, failure diagnosis, or an explicit
independent-reproduction requirement.

Create a separate result area on the shared repository filesystem:

```bash
repro_functional="${repro_run}/manual-reproduction"
mkdir -p \
  "${repro_functional}/cache" \
  "${repro_functional}/work-conda" \
  "${repro_functional}/work-local-sif" \
  "${repro_functional}/work-slurm-sif"
```

Repeat the reference Conda execution:

```bash
env XDG_CACHE_HOME="${repro_functional}/cache" \
  conda run --no-capture-output --name snakemake snakemake \
  --snakefile "$(pwd)/tests/container/${repro_tool}/Snakefile" \
  --directory "${repro_functional}/work-conda" \
  --conda-prefix "$(pwd)/.snakemake/conda" \
  --cores 2 \
  --config "resultdir=$(pwd)/${repro_functional}/conda" \
  "container=$(pwd)/${repro_sif}" \
  --profile "$(pwd)/profiles/conda-slurm"
```

Repeat direct local-SIF execution:

```bash
env XDG_CACHE_HOME="${repro_functional}/cache" \
  conda run --no-capture-output --name snakemake snakemake \
  --snakefile "$(pwd)/tests/container/${repro_tool}/Snakefile" \
  --directory "${repro_functional}/work-local-sif" \
  --conda-prefix "$(pwd)/.snakemake/conda" \
  --cores 2 \
  --config "resultdir=$(pwd)/${repro_functional}/local-sif" \
  "container=$(pwd)/${repro_sif}" \
  --software-deployment-method apptainer \
  --apptainer-args "--bind $(pwd):$(pwd) --cleanenv"
```

Repeat execution through the Slurm Apptainer profile:

```bash
env XDG_CACHE_HOME="${repro_functional}/cache" \
  conda run --no-capture-output --name snakemake snakemake \
  --snakefile "$(pwd)/tests/container/${repro_tool}/Snakefile" \
  --directory "${repro_functional}/work-slurm-sif" \
  --conda-prefix "$(pwd)/.snakemake/conda" \
  --cores 2 \
  --config "resultdir=$(pwd)/${repro_functional}/slurm-sif" \
  "container=$(pwd)/${repro_sif}" \
  --profile "$(pwd)/profiles/apptainer-slurm" \
  --apptainer-args "--bind $(pwd):$(pwd) --cleanenv"
```

Calculate content hashes exactly as the pipeline does and compare each mode
with the accepted fixture. Filenames are intentionally ignored; nonempty file
contents must have the same sorted SHA-256 multiset:

```bash
find "tests/container/${repro_tool}/expected" -type f -size +0c \
  -exec sha256sum {} + | awk '{print $1}' | sort \
  > "${repro_functional}/expected.hashes"

for repro_mode in conda local-sif slurm-sif; do
  find "${repro_functional}/${repro_mode}" -type f -size +0c \
    -exec sha256sum {} + | awk '{print $1}' | sort \
    > "${repro_functional}/${repro_mode}.hashes"
  diff -u \
    "${repro_functional}/expected.hashes" \
    "${repro_functional}/${repro_mode}.hashes"
done

conda run --no-capture-output -n container-pipeline python -m json.tool \
  "${repro_run}/functional/functional-validation.json"
```

Every `diff` must produce no output and return zero.

### Optional: reproduce scan evidence on a compute node

This is not required during the initial review of a recent successful scan.
Repeat it when the approved rescan interval has elapsed, a relevant advisory or
scanner policy changed, the retained evidence is suspect, or release policy
requires a fresh scan.

Do not run the resource-intensive scan on the login/head node. Start an
interactive Slurm allocation or submit an equivalent batch script, then run:

```bash
repro_scan="${repro_run}/manual-scan"
repro_scan_scratch="${SLURM_TMPDIR:-/scratch/${USER}}/vironext-manual-scan-${SLURM_JOB_ID}"
mkdir -p "${repro_scan}" "${repro_scan_scratch}"

conda run --no-capture-output -n apptainer apptainer build \
  --sandbox "${repro_scan_scratch}/sandbox" "${repro_sif}"
conda run --no-capture-output -n container-scanning syft \
  "dir:${repro_scan_scratch}/sandbox" \
  -o "cyclonedx-json=${repro_scan}/sbom.cdx.json"
conda run --no-capture-output -n container-scanning trivy rootfs \
  --format json --output "${repro_scan}/trivy.json" \
  "${repro_scan_scratch}/sandbox"
conda run --no-capture-output -n container-scanning grype \
  "dir:${repro_scan_scratch}/sandbox" -o json \
  > "${repro_scan}/grype.json"
```

Scanner databases change over time, so a later scan may correctly report
different findings. Record scanner versions and the scan date when comparing
results.

Review the retained or reproduced reports in a human-readable form:

```bash
conda run --no-capture-output -n container-pipeline python \
  containers/pipeline/manual_review/review_trivy.py \
  "${repro_run}/security/trivy.json"

conda run --no-capture-output -n container-pipeline python \
  containers/pipeline/manual_review/review_grype.py \
  "${repro_run}/security/grype.json"

conda run --no-capture-output -n container-pipeline python \
  containers/pipeline/manual_review/review_trivy_finding.py \
  "${repro_run}/security/trivy.json" CVE-YYYY-NNNN
```

Replace `CVE-YYYY-NNNN` with the finding being reviewed. A recorded fixed
version means that a remediation version is known; it does not mean the
installed package is already fixed.

### Verify a registry download

Pull into a new file, then compare it with the checksum published in the GitHub
Release and private release evidence:

```bash
repro_registry_tool="${repro_tool//_/-}"
conda run --no-capture-output -n apptainer apptainer pull \
  "${repro_tmp}/${repro_tool}-registry.sif" \
  "oras://ghcr.io/brama108/vironext-${repro_registry_tool}:<published-tag>"
sha256sum "${repro_tmp}/${repro_tool}-registry.sif"
conda run --no-capture-output -n apptainer \
  apptainer inspect --json "${repro_tmp}/${repro_tool}-registry.sif"
conda run --no-capture-output -n apptainer \
  apptainer test "${repro_tmp}/${repro_tool}-registry.sif"
```

The downloaded file's SHA-256 must equal the published SIF checksum, and its
revision label must equal the documented build-input commit.

## Cleanup and reruns

Detailed manual runbook: [Preview and perform cleanup](container-stages/15_clean.md).

### Outputs

Cleanup creates no new evidence. Depending on the selected mode, it resets or
removes the exact paths listed in [the cleanup runbook](container-stages/15_clean.md) and
may update or remove `test-results/containerization/<tool>/state.json`.

Cleanup is read-only unless `--apply` is supplied. Always preview first.

### Rerun only `document`

Preview:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  clean --stage document
```

Apply:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  clean --stage document --apply
```

This restores both Markdown documents from their templates, removes the current
run's review/Cline output, and returns `review-required` to `scanned`. It keeps
the SIF and earlier build, functional, and scan evidence.

### Regenerate freeze outputs

Preview and then apply:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  clean --stage freeze

conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  clean --stage freeze --apply
```

This removes the lock, generated definition, and build-input manifest and
returns `frozen` to `prepared`. It is supported only from `prepared` or
`frozen`; it preserves fixtures, review documents, and run directories.

### Complete restart

Preview and then apply:

```bash
conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  clean --stage all

conda run --no-capture-output -n container-pipeline \
  containers/container-pipeline \
  --config containers/<tool>/pipeline.yaml \
  clean --stage all --apply
```

This removes prepared and frozen generated files, both review documents,
`state.json`, and the selected tool's complete `runs/` tree, including SIFs,
logs, build evidence, scans, and functional-test results. Configuration, the
smoke test, and fixture directory remain. The deletion is not recoverable unless
the evidence was backed up.

## Failure behavior

- Controller validation and lifecycle failures return exit status 2 with an
  `ERROR:` message.
- The first freeze also intentionally returns 2 when files await review and a
  commit.
- A failed build remains `frozen`.
- A failed functional test remains `built`.
- A failed scan remains `functionally-validated`.
- A failed document run restores the deterministic Python draft and remains
  `scanned`.
- No controller subcommand pushes Git commits or container artifacts
  automatically. Only the CI push helpers (`ci_freeze_push.sh`,
  `ci_review_push.sh`) push, fast-forward only, with the `CI_JOB_TOKEN`.
- `freeze-finalize` can create only a confirmed local, path-limited commit.

Use `status` after a failure to confirm the retained lifecycle state before
retrying the failed stage.
