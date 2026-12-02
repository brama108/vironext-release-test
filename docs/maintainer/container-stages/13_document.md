# Stage 13: generate review-document drafts

## Purpose

Python extracts deterministic evidence, generates both Markdown documents, and
validates every inserted value. Local Cline/Qwen receives compact JSON embedded
directly in its prompt and returns only three structured narrative assessments.
It cannot edit the Markdown documents or make human decisions.

## Responsibility split

| Content | Source | Processing | Human action still required |
|---|---|---|---|
| Paths, hashes, versions, timestamps, package counts, scanner counts, test results, rule coverage, manifests, and evidence links | Retained pipeline evidence | Python extracts, validates, and writes the Markdown | Confirm the candidate and evidence during independent review |
| Review commands, automated-result columns, pending-review fields, lifecycle wording, deviations, and open items | Templates plus deterministic evidence | Python generates and protects the tables | Assign reviewer, execute or inspect the listed checks, and record the decision |
| Runtime-resource interpretation | Compact Python-generated `cline-input.json` | Cline returns one qualified narrative; Python validates and inserts it | Confirm production-only resources and limitations |
| Critical/High finding runtime relevance | Compact finding records from Python | Cline returns one preliminary `INTERPRETATION:` narrative; Python validates and inserts it into both documents | Security/risk owner verifies and dispositions findings |
| License-metadata explanation | SBOM and installed-inventory counts from Python | Cline explains recorded versus missing metadata; Python validates and inserts it | License/compliance owner makes the policy decision |
| Approval, exceptions, signatures, reviewer identity/date, release decision | Human review | Never filled by Cline; Python leaves explicit pending fields | Independent reviewer completes the consolidated review table |

The generated review directory contains:

- `evidence-manifest.json`: hashes of retained source evidence;
- `evidence-summary.json`: full deterministic Python summary;
- `cline-input.json`: retained copy of the minimal facts embedded in Cline's prompt;
- `cline-assessment.json`: Cline's final JSON response, validated and written by Python;
- `cline-output.ndjson`: Cline execution transcript; and
- `cline-instructions.md`: the exact constrained task.

## Manual evidence preparation

Resolve and inspect the retained evidence before using any model:

```bash
document_tool=sm_python315
document_state="test-results/containerization/${document_tool}/state.json"
document_run_id="$(conda run -n container-pipeline python -c \
  'import json,sys; print(json.load(open(sys.argv[1]))["run_id"])' \
  "${document_state}")"
document_run="test-results/containerization/${document_tool}/runs/${document_run_id}"
find "${document_run}/evidence" "${document_run}/functional" \
  "${document_run}/security" -type f -print | sort
sha256sum "${document_run}"/artifacts/*.sif
conda run -n container-pipeline python -m json.tool \
  "${document_run}/functional/functional-validation.json"
```

Use the review helpers from [Stage 10](10_scan.md) and inspect:

```bash
sed -n '1,320p' "containers/${document_tool}/VALIDATION.md"
sed -n '1,340p' "containers/${document_tool}/DEPENDENCY_REVIEW.md"
conda run --no-capture-output -n git git diff -- \
  "containers/${document_tool}/VALIDATION.md" \
  "containers/${document_tool}/DEPENDENCY_REVIEW.md"
```

## Manual drafting when Cline fails

If Cline fails, retain the deterministic Python draft and fill only the three
narrative assessments described above. For every statement record its evidence.
Use explicit wording such as `not tested` or `not recorded` when evidence is
absent. Required human actions belong only in the consolidated review table.

Do not manually claim:

- that a named reviewer executed a command;
- approval, acceptance, or `PASS` requiring human judgment;
- licence approval based only on detected metadata;
- that a known fixed version is already installed; or
- scientific or production validity not exercised by fixtures.

Validate table widths and inspect the exact edit scope:

```bash
conda run --no-capture-output -n git git diff --check -- \
  "containers/${document_tool}/VALIDATION.md" \
  "containers/${document_tool}/DEPENDENCY_REVIEW.md"
conda run --no-capture-output -n git git status --short
```

The controller validates Cline's JSON schema, verifies that neither Markdown
document nor retained evidence was changed unexpectedly, inserts the three
narratives itself, and then advances the state. Tool events remain visible in
`cline-output.ndjson` for audit but do not by themselves invalidate a correct
assessment. After manual repair, rerun `document` when possible rather than
fabricating `review-required` state.
