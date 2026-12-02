#!/usr/bin/env bash

# Intended Use
# ------------
# Verify that the sm_kaiju runtime exposes the commands or imports required by
# its production rules before larger scientific validation is attempted.
#
# Usage
# -----
# Run this smoke test inside the source environment, sandbox, or SIF.
#
# Functions and Imported Custom Functions
# ---------------------------------------
# This script defines and imports no custom functions. It calls installed tools.
#
# Workflow
# --------
# The installed runtime is the input. Each required command/import is checked.
# The stable output is the word "passed"; any missing dependency stops the test.

set -euo pipefail

command -v kaiju >/dev/null
command -v kaiju-addTaxonNames >/dev/null
printf 'smoke test passed\n'
