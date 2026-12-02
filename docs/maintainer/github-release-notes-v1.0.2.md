# ViroNEXT 1.0.2

ViroNEXT 1.0.2 introduces containerized execution of the metagenomics
workflow, updates the workflow runtime to Snakemake 9.27.0, and improves local
and SLURM setup and execution.

## Highlights

- Added validated Apptainer containers for the workflow tools and their
  versioned GHCR locations.
- Updated Snakemake to 9.27.0 and added the Snakemake SLURM executor plugin.
- Replaced the former Python 3.9 workflow environment with `sm_python315`.
- Added generated local and SLURM Apptainer profiles through `setup.sh`.
- Clarified temporary-directory handling: local runs require a writable local
  directory, while SLURM runs use the configured directory on compute nodes.
- Added support for Snakemake reports with `--report --report-after-run`.
- Simplified the configuration and execution-profile layout.
- Added the validated-container build, test, scan, review, integration, and
  publication workflow.

## Compatibility

The local pipeline installation was tested with:

- Conda 26.9.4
- Snakemake 9.27.0
- Apptainer 1.5.4 for the recorded container validations

## Installation and execution

See the [README](../../README.md) for setup instructions and examples for
local and SLURM execution.

## Container integrity and provenance

The SHA-256 values below are the recorded digests of the approved SIF
artifacts. Before publishing these notes, pull every referenced image and
confirm that its complete SHA-256 digest matches the recorded value. The
GitHub snapshot commit must also be added after the public export completes.

GitLab release commit: `6955cb37572d4283e43a53d3ea93b87eaf6d522a`

GitHub snapshot commit: `<add full GitHub snapshot commit after publication>`

| Container | Version and build-input commit | Approved SIF SHA-256 |
| --- | --- | --- |
| `sm_bbmap` | `v1-9c25ddeadc59f282d13b8b624a3ae39dd0c7177e` | `e96029b2a3bef3ba36953604ac454b98cc2a2871cdd8c3791571a8287133f55f` |
| `sm_bedgraphtobigwig` | `v1-010a8c4fed8262aa718003a7d50bb4b5a5212fce` | `629eb3ef56cfb8404b76e51969e5069703cceb6e636cf3b82a9dde5d1c99cfee` |
| `sm_bedtools` | `v1-2a1ebf6696a375b987e4184ffa00abe3655b6ba7` | `2efa2040ee4c8cc1b8de9ce75c7f1ae772adb1c7ae8e77e6c04b1ae3aaeb85cf` |
| `sm_blastn` | `v1-3207a501f3b1b865298a3486cff7898bf03cd9e5` | `fa812ee367a520361e27d53dd4233c6b04108e12c1d9245f81e3bd5f2426ea90` |
| `sm_bwa-mem2` | `v1-0167e97b3d7a82c2c92f02ab64974cec4733610b` | `db2e6eec41ba4ded2764d3fb9f735fe146d7cb4fca4b4554e8f21fa4b160720d` |
| `sm_cdbtools` | `v1-d11660c68afe6143da56fd7f7f3f87d25e64d3b9` | `ee7d34c4e63ea70f641a8c4b8c346309064b1edd37d6cd37d2fa309bc4757f05` |
| `sm_cutadapt` | `v1-456bb802cc104e7e12d60df1553298509a05b74e` | `90bbbb0830a41fde67bc5b5135a3217a6786cfe61d85c0634e03d8cddb8928bf` |
| `sm_diamond` | `v1-29e8701e1c2c1ba972bf9ed5d5a397649bc969ea` | `6049d4761bc130714270f58e20ce389fe059b67bf1cb8072c1412badc5d4d09d` |
| `sm_fastq-screen` | `v1-900cc3fe0b12b98fb43a671c19180cb1039e3a10` | `e3f1439f7de8649c99b00bd04eb4c3111be953a7fdeaa21a23f6adf042efdb45` |
| `sm_fastqc` | `v1-ae7e596115974209a1d35fb44a02950e8ac8f1db` | `e059d34c1b740c801cc7c6f07c951f8dbdb77067834cc199cd9153ad7060db69` |
| `sm_kaiju` | `v1-8541e091e3084059e971c199e763eb2356c98dc4` | `8d914ea2697a99777ecbc7205af5535e45f22969e7da4f4d2a2e5179f1a17ef9` |
| `sm_krona` | `v1-f395ba2d9c259f5c98b5db784bc1df8a385d0e17` | `f9e28c6eb461afae41ef780f763d4c1c35be86487120a545402369448e6992ec` |
| `sm_multiqc` | `v1-3062d43f5bf6ece8ba123e905cfa1324120de11b` | `18f7dbc7260b12c6cc0cd48de2a1fde5bb7e14e2cb399406fe97d7150fc4d596` |
| `sm_python315` | `v1-319c1e578af5c6d7a29b1590c1831a35e5ac7f76` | `0887b76f33596ed59030b1db78156a853e90c927253663568420eaa97b195761` |
| `sm_sambamba` | `v1-e472a55f4ab3ca3db0e9b128b46f753183aac5a9` | `f95ec8cc442b282276fba16b9d751d9bddc2e6c3602b5db59a28a1a215e8488e` |
| `sm_samtools` | `v1-9045490e1b89` | **Missing validation record and approved SIF digest; resolve before release.** |
| `sm_spades` | `v1-0f78077595146826a282296c8126b3ecb80d3d94` | `d97a12322198a35ac49d9a4e8cfaddc2f49b88eec13ddcf20ddbfc1f6fd568f8` |
| `sm_validatefastq` | `v1-8f38b8d6b6cef35594eb58aae2bfd9bb1be1c2d1` | `0624e1bec8f7862d4bb2a7832adf069ca9fd83cf7a62b24e760648ea1233568e` |
| `sm_virhunter` | `v1-aabfe661cefa49d26fd9189aa96ee5001b31695c` | `ad0114d1e93315082dff762f42192aa14da5e771294bc566e3f7b9c482af9ed6` |
| `sm_wordcloud` | `v1-60689cb48126ac8bce9659f67af97a791b7e1f30` | `cfcac6557b03de19e4ef8b13c11ea75b2b162d4fbe37687a6f8189089a57046d` |
| `snakemake` | `v1-135c4393e6c37e501b7ad8952cc51592e2a0a8c6` | `ff673c7d64c4ecc6f311011931af72ae88395dff4d13369658cffa65cf780532` |

Container images are available below
`oras://ghcr.io/brama108/vironext/<container>:<version>-<commit-short>` as
listed in `config/config.yaml`.

## Validation note

The recorded container validations include functional tests, vulnerability
scans, dependency review, and human approval. A recorded SHA-256 digest proves
artifact identity; it does not by itself establish security or functional
correctness. Consult each container's `VALIDATION.md` and
`DEPENDENCY_REVIEW.md` for the detailed evidence and accepted limitations.

## Known release blockers

- Add and approve the missing `sm_samtools` validation record and SIF digest.
- Verify every published GHCR artifact against its approved SIF SHA-256.
- Verify the exported build-input and fixture manifests in the exact GitHub
  snapshot.
- Replace the GitHub snapshot placeholder above with the full public commit.

Do not publish these notes as final while any blocker remains unresolved.
