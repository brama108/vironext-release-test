# Maintainer documentation

These procedures describe repository maintenance, container validation, and
public release operations. Generated evidence and container-specific review
records remain beside their container or run rather than under `docs/`.

## Procedures

- [Container pipeline SOP](container-pipeline.md) — complete lifecycle,
  state transitions, output paths, review boundaries, and optional independent
  reproduction.
- [Per-stage container runbooks](container-stages/) — one manual recovery and
  reproduction guide for every stage.
- [Public GitHub release procedure](public-github-release.md) — reviewed GitLab
  development and container artifacts, sanitized GitHub source publication,
  unchanged container registry upload, and provenance records.
- [Container and public-release TODOs](TODO.md) — outstanding correctness,
  automation, publication, provenance, and documentation work.

## Documentation retained beside code or evidence

- `containers/pipeline/README.md` explains the controller implementation and
  development setup.
- `tests/container/<tool>/README.md` explains an individual fixture.
- `containers/<tool>/VALIDATION.md` and `DEPENDENCY_REVIEW.md` belong to the
  reviewed container candidate.
- `test-results/containerization/<tool>/runs/<run-id>/` contains run-specific
  build, test, scan, and documentation evidence.
