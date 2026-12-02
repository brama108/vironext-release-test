# Stage 10: generate and review scan evidence

## Purpose

Scanning creates an SBOM and two independent vulnerability reports for the
accepted SIF. Scanner success proves report generation, not risk acceptance.

## Mandatory normal review

Routine review examines the retained scanner versions, SBOM, Trivy report,
Grype report, and human-readable summaries. It does not rerun the scanners when
the completed scan is recent and its evidence is intact:

```bash
scan_evidence="test-results/containerization/sm_python315/runs/<run-id>/security"
conda run -n container-pipeline python \
  containers/pipeline/manual_review/review_trivy.py \
  "${scan_evidence}/trivy.json"
conda run -n container-pipeline python \
  containers/pipeline/manual_review/review_grype.py \
  "${scan_evidence}/grype.json"
```

Review each relevant Critical and High finding, installed and fixed versions,
package locations, runtime relevance, disposition, owner, and rescan condition.

## Optional reproduction on a compute node

Repeat the scan when evidence is missing or suspect, the rescan interval has
elapsed, a relevant advisory or scanner policy changed, dependencies changed,
or release policy requires a fresh scan. Do not run it on the login node.

Resolve the accepted SIF:

```bash
scan_tool=sm_python315
scan_state="test-results/containerization/${scan_tool}/state.json"
scan_sif="$(conda run -n container-pipeline python -c \
  'import json,sys; print(json.load(open(sys.argv[1]))["sif_path"])' \
  "${scan_state}")"
scan_run_id="$(conda run -n container-pipeline python -c \
  'import json,sys; print(json.load(open(sys.argv[1]))["run_id"])' \
  "${scan_state}")"
scan_output="test-results/containerization/${scan_tool}/runs/${scan_run_id}/manual-scan"
scan_scratch="${SLURM_TMPDIR:-/scratch/${USER}}/vironext-scan-${SLURM_JOB_ID}"
mkdir -p "${scan_output}" "${scan_scratch}"
```

Inside an interactive Slurm allocation or equivalent batch job:

```bash
conda run --no-capture-output -n apptainer apptainer build \
  --sandbox "${scan_scratch}/sandbox" "${scan_sif}"
conda run -n container-scanning syft version > "${scan_output}/syft-version.txt"
conda run -n container-scanning trivy --version > "${scan_output}/trivy-version.txt"
conda run -n container-scanning grype version > "${scan_output}/grype-version.txt"
conda run --no-capture-output -n container-scanning syft \
  "dir:${scan_scratch}/sandbox" \
  -o "cyclonedx-json=${scan_output}/sbom.cdx.json"
conda run --no-capture-output -n container-scanning trivy rootfs \
  --format json --output "${scan_output}/trivy.json" \
  "${scan_scratch}/sandbox"
conda run --no-capture-output -n container-scanning grype \
  "dir:${scan_scratch}/sandbox" -o json > "${scan_output}/grype.json"
```

Validate JSON syntax:

```bash
for scan_report in sbom.cdx.json trivy.json grype.json; do
  conda run -n container-pipeline python -m json.tool \
    "${scan_output}/${scan_report}" > /dev/null
done
```

Produce human-readable summaries from the canonical retained evidence:

```bash
scan_evidence="test-results/containerization/${scan_tool}/runs/${scan_run_id}/security"
conda run --no-capture-output -n container-pipeline python \
  containers/pipeline/manual_review/review_trivy.py \
  "${scan_evidence}/trivy.json"
conda run --no-capture-output -n container-pipeline python \
  containers/pipeline/manual_review/review_grype.py \
  "${scan_evidence}/grype.json"
conda run --no-capture-output -n container-pipeline python \
  containers/pipeline/manual_review/review_trivy_finding.py \
  "${scan_evidence}/trivy.json" CVE-YYYY-NNNN
```

Scanner databases change. Record scan time and scanner/database versions when
comparing a manual rerun with the original evidence. Review every relevant
Critical and High finding, fix availability, package location, runtime
relevance, exception, owner, and rescan condition.
