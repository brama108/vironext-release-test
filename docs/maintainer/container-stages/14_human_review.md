# Stage 14: perform the independent human review

## Purpose

The human reviewer verifies the automated draft against immutable evidence and
records the decisions automation is not authorized to make.

The independent review is mandatory. Rebuilding the SIF, repeating all three
functional executions, and rerunning Syft/Trivy/Grype are not mandatory unless
evidence is missing or contradictory, inputs changed, a rescan is due, a
failure is being diagnosed, or institutional policy requires repetition.

## Evidence commands

Resolve the current run and review the candidate identity:

```bash
human_tool=sm_python315
human_state="test-results/containerization/${human_tool}/state.json"
human_run_id="$(conda run -n container-pipeline python -c \
  'import json,sys; print(json.load(open(sys.argv[1]))["run_id"])' \
  "${human_state}")"
human_sif="$(conda run -n container-pipeline python -c \
  'import json,sys; print(json.load(open(sys.argv[1]))["sif_path"])' \
  "${human_state}")"
human_run="test-results/containerization/${human_tool}/runs/${human_run_id}"
sha256sum "${human_sif}"
cat "${human_run}/evidence/$(basename "${human_sif}").sha256"
conda run -n apptainer apptainer inspect --json "${human_sif}"
sha256sum --check "containers/${human_tool}/BUILD_INPUT_SHA256SUMS"
sha256sum --check "tests/container/${human_tool}/SHA256SUMS"
```

Review functional and security evidence:

```bash
conda run -n container-pipeline python -m json.tool \
  "${human_run}/functional/functional-validation.json"
conda run -n container-pipeline python \
  containers/pipeline/manual_review/review_trivy.py \
  "${human_run}/security/trivy.json"
conda run -n container-pipeline python \
  containers/pipeline/manual_review/review_grype.py \
  "${human_run}/security/grype.json"
```

Inspect the proposed documents and their diff:

```bash
sed -n '1,360p' "containers/${human_tool}/VALIDATION.md"
sed -n '1,380p' "containers/${human_tool}/DEPENDENCY_REVIEW.md"
conda run --no-capture-output -n git git diff -- \
  "containers/${human_tool}/VALIDATION.md" \
  "containers/${human_tool}/DEPENDENCY_REVIEW.md"
```

## Required human decisions

For every review-table row, record the commands actually executed, result,
personal review date, reviewer, decision, and comments or exceptions. Explicitly
decide vulnerability disposition, licences, intended use and exclusions,
fixture coverage, sensitive-data limitations, artifact retention/access,
signature or attestation status, rollback, and rescan cadence.

Use only the permitted decision vocabulary in the templates. `Approved` is
appropriate only after every release-blocking item is closed or consciously
accepted by an authorized reviewer. Commit the completed documents without
rewriting the already reviewed build-input commit.

The normal mandatory evidence checks are:

1. verify both SHA-256 manifests and the retained SIF checksum;
2. compare `build_input_commit` with the SIF revision label;
3. review the retained build and smoke-test logs;
4. review `functional-validation.json` and all three functional logs;
5. review retained SBOM, Trivy, and Grype evidence and record dispositions;
6. close or accept every release-blocking item; and
7. record the reviewer's own date, identity, decision, and comments.

## Record the validation commit

Complete the human review before recording its Git identity. The first commit
that introduces the completed review documents must retain this line in
`VALIDATION.md`:

```text
- Validation-record commit: `pending`
```

Commit the completed documents without amending the reviewed build-input
commit:

```bash
conda run --no-capture-output -n git git add -- \
  "containers/${human_tool}/VALIDATION.md" \
  "containers/${human_tool}/DEPENDENCY_REVIEW.md"
conda run --no-capture-output -n git git commit \
  -m "Add ${human_tool} container validation records"
```

Obtain the full SHA of that commit:

```bash
validation_commit="$(conda run -n git git rev-parse HEAD)"
printf '%s\n' "${validation_commit}"
```

Replace `pending` in the `Validation-record commit` field with that complete
SHA. Then create a separate follow-up commit containing only that reference:

```bash
conda run --no-capture-output -n git git add -- \
  "containers/${human_tool}/VALIDATION.md"
conda run --no-capture-output -n git git commit \
  -m "Record ${human_tool} validation commit"
```

Do not use `git commit --amend` or force-push: changing the first commit would
change its SHA and make the recorded reference incorrect.
