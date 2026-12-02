<p align="center">

<!-- ===================== -->
<!--      LOGO             -->
<!-- ===================== -->

<img src="docs/images/vironext_logo.png" alt="ViroNEXT logo" width="100%">

<!-- Placeholder for ViroNEXT logo -->

</p>

<p align="center">

<b>Reliable viral detection from metagenomic sequencing data with stringent false-positive control</b>

</p>

<p align="center">

<!-- Activate badges before the public release -->

[![Web Portal](https://img.shields.io/badge/Web%20Portal-Online-success)](https://stats.uptimerobot.com/FU5jYspyB7)
<!-- 
[![Latest Release](https://img.shields.io/github/v/release/<USER>/ViroNEXT)]()
-->
[![Latest Release](https://img.shields.io/github/v/release/brama108/vironext?display_name=tag)](https://github.com/brama108/vironext/releases/latest)


<!-- Add license
[![License](https://img.shields.io/badge/License-GPLv3-blue.svg)]()
-->

<!-- Add DOI badge after publication -->

</p>

---

## Overview

ViroNEXT is a freely available end-to-end platform for viral detection from metagenomic short-read sequencing data.

The workflow combines reference-based classification, machine-learning–assisted viral sequence classification and multiple orthogonal validation strategies to enable reliable viral detection while minimizing false-positive classifications.

Designed for researchers and public health laboratories, ViroNEXT supports applications including:

- Pathogen discovery
- Metagenomic profiling
- Surveillance of emerging viral threats

ViroNEXT can be accessed through a publicly available web portal or executed locally as a Snakemake workflow.

Maintainers publish reviewed releases to the public repository by following the
[GitHub release procedure](docs/maintainer/public-github-release.md).

---

# 🌐 Analyze Your Data Online

No installation required.

No command line required.

No bioinformatics expertise required.

### Web Portal

https://vironext.bihealth.org/

The web portal provides

- Upload of paired-end or single-end FASTQ files
- Fully automated analysis
- Interactive HTML reports
- Viral genome assemblies
- Alignment files
- Downloadable result package

---

# Workflow

ViroNEXT integrates complementary analytical strategies to maximize viral detection while maintaining stringent control of false-positive classifications.

<p align="center">

 <img src="docs/images/vironext_intro.gif" width="100%" alt="ViroNEXT demo">

</p>

---

# Key Features

- End-to-end viral metagenomics workflow
- Hybrid reference-based and machine-learning viral sequence classification
- Detection of highly divergent viral sequences
- Multiple orthogonal validation strategies
- Stringent false-positive control
- Automated interactive HTML reports
- Public web interface
- Snakemake workflow
- Freely available for research use

---

# Quick Start

## Option 1 — Web Portal (Recommended)

Upload your sequencing data directly through the ViroNEXT web interface.

👉 https://vironext.bihealth.org/

---

## Option 2 — Local Installation

### Prerequisites

The local pipeline installation has been tested with Conda 26.9.4 and
Snakemake 9.27.0.

Before running the setup, ensure that:

- Snakemake is installed in the active environment. SLURM execution also
  requires the Snakemake SLURM executor plugin.
- Apptainer is available locally and on every SLURM execution node.
- For SLURM execution, `sbatch` and `srun` are available and the user is
  permitted to submit jobs.
- The FASTQ directory and reference bundle are readable from every execution
  node.
- For local execution, the selected temporary directory exists and is
  writable on the local machine. For SLURM execution, it exists and is
  writable on every compute node; it does not need to exist on the headnode.

The setup script configures ViroNEXT, but does not install software, download
the reference bundle, test cluster access or start the workflow.

### Configure ViroNEXT

Clone the repository:

```bash
git clone https://github.com/brama108/ViroNEXT.git
cd ViroNEXT
```

Download and unpack the ViroNEXT reference bundle. Its directory must contain:

```text
FastqscreenGenomes/
krona_taxonomy/
ML_weights/virhunter/
```

Configure the input, reference data, temporary storage and execution profile:

```bash
bash setup.sh
```

The script prompts for the FASTQ directory, reference-bundle root, writable
temporary directory and execution type (`local` or `slurm`). It writes:

- `config/run.yaml`
- `profiles/user-apptainer-local/config.yaml` or
  `profiles/user-apptainer-slurm/config.yaml`

The FASTQ directory is mounted read-only at its absolute path, the reference
bundle is mounted read-only as `/container/databases`, and the selected
temporary directory is mounted read-write as `/scratch`.

For a local profile, the setup script verifies that the temporary directory
exists and is writable. For a SLURM profile, it does not require the path to be
available on the headnode; the directory must instead exist and be writable on
the compute nodes where Apptainer starts.

Running `setup.sh` again replaces `config/run.yaml` and the generated profile
for the selected execution type. Do not keep manual changes in generated files,
because they will be overwritten. Paths containing spaces should be avoided.

### Validate and run

Run the validation command printed by `setup.sh`. For example, a local setup
prints a command equivalent to:

```bash
snakemake \
  --snakefile workflow/Snakefile \
  --configfile config/run.yaml \
  --profile profiles/user-apptainer-local \
  --dry-run
```

Review the dry-run and resolve any missing inputs or cluster configuration.
When it succeeds, start the workflow with the same command without
`--dry-run`:

```bash
snakemake \
  --snakefile workflow/Snakefile \
  --configfile config/run.yaml \
  --profile profiles/user-apptainer-local \
  --report \
  --report-after-run
```

For SLURM, use the generated `profiles/user-apptainer-slurm` profile. Clusters
that require an account, partition or node exclusions need the corresponding
Snakemake SLURM settings, for example:

```yaml
default-resources:
  slurm_account: "ACCOUNT"
  slurm_partition: "PARTITION"
  slurm_extra: "--exclude=NODE"
```

These site-specific settings are not currently collected by `setup.sh` and
must be added again if the generated SLURM profile is replaced by a later setup
run.

For the maintained institutional Conda configuration, run from the repository
root with the versioned Conda configuration and SLURM profile:

```bash
snakemake \
  --snakefile workflow/Snakefile \
  --configfile config/config_conda.yaml \
  --profile profiles/conda-slurm \
  --report \
  --report-after-run
```

This mode uses `config/fastq_screen_conda.conf`, whose database paths are
specific to the configured institutional filesystem.

---

# Input

Supported input formats

- Paired-end FASTQ
- Single-end FASTQ

---

# Output

ViroNEXT automatically generates

- Interactive HTML report
- Viral genome assemblies (FASTA)
- Alignment files (BAM)
- Taxonomic classification tables
- Summary statistics

Intermediate files are retained to ensure reproducibility.

---

# Example Analysis

A complete example analysis is included in the repository.

```
├── example/
│   ├── data/
│   │   └── cs063_R1_001.fastq.gz
│   └── expected_results/
│       ├── IGV/
│       │   ├── cs063_R1R2_sorted_filtered.bam
│       │   ├── cs063_R1R2_sorted_filtered.bam.bai
│       │   └── cs063_references.fasta
│       └── cs063_v1.0.1_report.html
```

The example dataset allows users to verify their installation and explore the generated report without using their own sequencing data.

---

# Documentation

Additional documentation can be found in the `docs/` directory.

- Installation Guide
- User Guide
- Example Analysis
- Frequently Asked Questions

---

# Citation

**Publication pending**

If you use ViroNEXT in your research, please cite the accompanying publication once available.

Until then, please cite this GitHub repository.

---

# License

ViroNEXT is free and open-source software licensed under the
GNU General Public License version 3.0 (GPL-3.0-only).

You may use, modify, and redistribute ViroNEXT under the terms
of this license. Distributed modified versions must comply with
the GPL-3.0 license requirements, including making the
corresponding source code available to recipients.

See the [LICENSE](LICENSE) file for details.

---

# Disclaimer

ViroNEXT is intended for **research use only**.

It has **not** been developed or validated for clinical diagnostic use and should not be used as the sole basis for clinical decision making.

---

# Contact

For bug reports, feature requests and general questions, please use the **GitHub Issues** page.

For other questions please contact:

**Markus Braun**  
Paul-Ehrlich-Institut  
Bundesinstitut für Impfstoffe und biomedizinische Arzneimittel 
Paul-Ehrlich-Straße 51-59  
63225 Langen  
Germany

📧 bioinformatics [at] pei [dot] de

