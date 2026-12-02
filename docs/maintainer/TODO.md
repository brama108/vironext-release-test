# Container and public-release TODOs

## Intended use

This file tracks unfinished work for the container lifecycle, GitLab CI/CD,
GHCR publication, and the sanitized public GitHub release. It is not release
evidence and does not replace the human validation records for a container.

## Immediate correctness work

- [ ] Resolve the CRLF-related `git diff --check` failures in the Snakemake
  rule files changed by container integration. Preserve intentional file
  content while ensuring newly inserted `container:` lines do not introduce
  trailing-whitespace errors.
- [ ] Run the complete test suite after resolving the line-ending issue.
- [ ] Run `document` again for `sm_python315` with the updated Cline response
  parser and review the generated deterministic and narrative content.
- [ ] Confirm that every active `pipeline.yaml` has the intended
  `image_version` before integration or publication.
- [ ] Review the generated, currently untracked `sm_python315` validation and
  dependency-review documents and commit them only after human approval.

## Release approval and lifecycle

- [ ] Add an explicit, machine-readable acceptance command and transition:
  `review-required -> accepted`.
- [ ] Record reviewer identity, decision, decision time, validation-record
  commit, and approved SIF SHA-256 in the accepted state.
- [ ] Change `publish` to require `accepted` state instead of treating
  `publish --yes` as the complete approval record.
- [ ] Define and document the rejected and approved-with-exceptions paths.

## GHCR publication

- [ ] Enforce that an existing GHCR tag cannot be overwritten with different
  content. An existing identical artifact may be treated as an idempotent
  publication.
- [ ] Add an anonymous pull after publication to prove that the package is
  publicly accessible, then verify the downloaded SIF SHA-256 again.
- [ ] Decide whether to run the inexpensive embedded `apptainer test` after
  the registry pull. Full functional tests do not need to be repeated when the
  downloaded SIF is byte-identical.
- [ ] Record the GHCR OCI manifest digest separately from the SIF SHA-256.
- [ ] Define registry package retention and deletion responsibilities.

## GitLab CI/CD orchestration

- [ ] Add mandatory GitLab CI jobs for controller unit tests, schema validation
  of every `pipeline.yaml`, shell syntax checks, public-export tests, and the
  production Snakemake dry-run.
- [ ] Represent build, functional test, scan, documentation, acceptance, and
  publication as dependent CI jobs with retained artifacts and evidence.
- [ ] Add a protected manual publication job restricted to protected release
  tags and authorized maintainers.
- [ ] Store the GHCR credential as a protected, masked CI variable and pass it
  through standard input. Do not expose it in commands, logs, or files.
- [ ] Ensure the CI publication job receives the exact approved SIF rather
  than rebuilding it.
- [ ] Define artifact retention periods long enough for review, publication,
  incident investigation, and reproducibility requirements.

## Public GitHub release

- [ ] Automatically record the mapping between the GitLab build-input commit,
  GitLab release commit, GitHub snapshot commit, SIF SHA-256, GHCR URI, and OCI
  manifest digest.
- [ ] Add the source-to-snapshot mapping to machine-readable release metadata.
- [ ] Automate GitHub Release creation with container versions, registry URIs,
  checksums, embedded revisions, manifest-verification results, and validation
  status.
- [ ] Ensure publication waits until the sanitized GitHub snapshot exists and
  its exported build-input and fixture manifests pass verification.
- [ ] Review every public configuration for internal paths, private URLs,
  credentials, personal data, and non-public example inputs.

## Supply-chain maturity

- [ ] Decide whether project policy requires signing the SIF or OCI artifact.
- [ ] Sign or attest the SBOM and release provenance when signatures are
  required.
- [ ] Evaluate in-toto or SLSA-compatible provenance for build and publication
  records.
- [ ] Define key ownership, rotation, revocation, and incident-response
  procedures before enabling release signing.

## Documentation cleanup

- [ ] Review the historical GHCR migration document after the deleted
  `sm-python315` package is no longer operationally relevant; archive or remove
  the historical procedure when its evidence-retention period permits.
- [ ] Keep the public release procedure synchronized with controller commands,
  lifecycle states, registry naming, and CI behavior.
- [ ] Document which validation records remain private and which sanitized
  evidence is included in a public GitHub Release.
