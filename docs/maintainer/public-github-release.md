# Publishing a ViroNEXT release to GitHub

## Intended use

This guide describes how maintainers publish a reviewed ViroNEXT release from
the private GitLab development repository to the public GitHub repository. It
also describes how the container images built and validated on GitLab are
published without rebuilding them from the public snapshot.

## Recommended release sequence

1. Finish development for every changed container on GitLab. Assign or
   increment its container version independently of the ViroNEXT release
   version; unchanged containers retain their existing version.
2. Confirm `registry_base`, `conda_env`, and `image_version` in each changed
   container's `pipeline.yaml`. These values and the later GitLab build-input
   commit determine the final registry URI.
3. Merge the changes into GitLab `master`. From a clean, committed checkout,
   run the complete container pipeline for every changed container. The
   pipeline freezes the build inputs, embeds the full GitLab
   `build_input_commit` in `org.opencontainers.image.revision`, builds the SIF,
   and performs the required tests, scans, and human review.
4. Retain each approved SIF as the release artifact together with its full
   SHA-256 checksum and evidence. Do not rebuild or modify the SIF after
   approval. Run `integrate --apply` so the generated URI is written to
   `config/config.yaml`. A published tag must never be reused for different
   content.
5. Confirm that the intended ViroNEXT release commit contains the exact
   manifest-controlled inputs used for each approved SIF. Create and push an
   annotated ViroNEXT release tag:

   ```bash
   git tag -a v1.1.0 -m "ViroNEXT v1.1.0"
   git push origin v1.1.0
   ```

6. Manually approve the GitLab release job. The job produces and pushes the
   sanitized GitHub snapshot.
7. Capture the resulting full GitHub snapshot commit SHA. Check out that exact
   public commit and verify the exported build-input and fixture manifests for
   every changed container:

   ```bash
   git clone https://github.com/brama108/vironext.git
   cd vironext
   git checkout --detach <full-github-sha>
   test "$(git rev-parse HEAD)" = "<full-github-sha>"
   sha256sum --check containers/sm_python315/BUILD_INPUT_SHA256SUMS
   sha256sum --check tests/container/sm_python315/SHA256SUMS
   ```

   These checks demonstrate that the public snapshot contains the protected
   inputs represented by the manifests. They do not rebuild the approved SIF.
8. Immediately before upload, recalculate the checksum of the retained GitLab
   artifact and compare it with the approved checksum:

   ```bash
   sha256sum --check sm_python315-v2.sif.sha256
   apptainer inspect --json sm_python315-v2.sif
   ```

9. Log in without placing a token in the command history, then use the
   container pipeline to push and verify that exact retained SIF at its
   deterministic registry location:

   ```bash
   apptainer registry login --username <github-user> oras://ghcr.io
   conda run --no-capture-output -n container-pipeline \
     containers/container-pipeline \
     --config containers/sm_python315/pipeline.yaml \
     publish --yes
   ```

10. Pull the published image once and verify that its SHA-256 equals the
    approved GitLab artifact checksum. Run the relevant tests against the
    downloaded artifact. A checksum mismatch blocks the release.
11. Create a GitHub Release for `v1.1.0`. Record the provenance mapping and
    validation information described under **Release records**.

## Container download locations

Generate the container URIs with `integrate --apply` before creating the GitLab
release tag. The command records each URI in the central configuration, and the
export job publishes that standard `config/config.yaml`. For example:

```yaml
containers:
  sm_python315: "oras://ghcr.io/brama108/vironext/sm_python315:v2-<commit-short>"
  sm_bedtools: "oras://ghcr.io/brama108/vironext/sm_bedtools:v1-<commit-short>"
```

The pipeline uses `conda_env` unchanged as the image component and combines the
independently managed container version with the first 12 characters of the
GitLab `build_input_commit`. It is therefore known before the GitHub snapshot
is created and avoids a circular
dependency on the GitHub SHA. The `integrate` step writes this URI to the
central configuration, and `publish --yes` uploads and verifies the artifact.
After upload, put the approved SIF SHA-256 checksums in the GitHub Release and
the private release evidence. Never overwrite a published tag with different
content.

## Commit identity requirement

`org.opencontainers.image.revision` identifies the commit containing the exact
inputs used to build an image. The current per-container pipeline supplies this
value through `BUILD_INPUT_COMMIT`. Because the final artifact is built on
GitLab, this value is the full GitLab `build_input_commit`. Do not replace it
with the later GitHub snapshot SHA: the SIF was not built from that GitHub
commit, and changing a label would modify the approved artifact.

The public-export script copies only containers that have a
`BUILD_INPUT_SHA256SUMS`. Checksum verification in the export script is
currently disabled. For each such container, it exports the manifest-listed
definition, dependency records, smoke test, configuration, source environment,
and functional fixture. It does
not export SIFs, run evidence, caches, or complete internal review documents.

After publication, verify both exported manifests in the exact GitHub snapshot.
The release record maps the embedded GitLab build-input commit to that public
snapshot commit. This mapping provides a public location for the disclosed
inputs without claiming that the SIF was built from the GitHub commit.

## Release records

The public GitHub Release should list, for every container:

- container name and independently managed container version;
- non-overwritten OCI/ORAS URI;
- complete SHA-256 checksum of the approved and published SIF;
- GitLab build-input commit embedded in the SIF;
- corresponding GitHub snapshot commit;
- result of the exported manifest verification;
- confirmation that the downloaded registry artifact matches the approved SIF;
  and
- validation status.

The private release evidence should additionally retain the GitLab release
commit, artifact and run identifiers, export-script digest, detailed review
decision, and the mapping between all source, snapshot, and artifact records.
