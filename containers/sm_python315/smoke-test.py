"""Run a minimal functional test for the Python reporting container.

Intended Use
------------
Run inside the candidate sandbox and SIF to verify exact reporting-library
versions and real Plotly/Kaleido JPEG rendering.

Usage
-----
Execute ``python smoke-test.py`` inside the prepared container environment.

Functions
---------
``main`` checks installed versions, builds a small table and bar chart, renders
a temporary JPEG, and validates that output.

Imported Custom Functions
-------------------------
None. Imports come from Python's standard library or installed dependencies.

Workflow
--------
Inputs are the installed Python packages and a writable temporary directory.
``main`` checks versions, creates synthetic in-memory data, renders it, and
outputs one success message. Temporary image data is automatically removed.
"""

import os
from importlib.metadata import version
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy
import pandas
import plotly.graph_objects as go

# Kaleido renders figures with a headless Chromium subprocess that writes its
# shared-memory/user-data files to its temp directory (follows $TMPDIR). On a
# SLURM node the inherited $TMPDIR may point at a host path (e.g. /scratch) that
# does not exist inside the Apptainer container, which makes Chromium abort with
# an out-of-memory error. Force a temp dir that always exists in the container.
os.environ["TMPDIR"] = "/tmp"
os.environ["TMP"] = "/tmp"
os.environ["TEMP"] = "/tmp"


EXPECTED_VERSIONS = {
    "numpy": "2.5.4",
    "pandas": "3.0.6",
    "plotly": "5.24.1",
    "kaleido": "0.2.1",
}


def main() -> None:
    """Verify versions and test that Plotly can render a valid JPEG."""
    installed_versions = {
        "numpy": version("numpy"),
        "pandas": version("pandas"),
        "plotly": version("plotly"),
        "kaleido": version("kaleido"),
    }
    if installed_versions != EXPECTED_VERSIONS:
        raise RuntimeError(
            "Unexpected package versions: "
            f"expected {EXPECTED_VERSIONS}, found {installed_versions}"
        )

    frame = pandas.DataFrame(
        {"category": ["A", "B", "C"], "value": numpy.array([1, 3, 2])}
    )
    figure = go.Figure(data=go.Bar(x=frame["category"], y=frame["value"]))

    with TemporaryDirectory(prefix="vironext-smoke-") as temporary_directory:
        output = Path(temporary_directory) / "plotly-kaleido-smoke.jpg"
        figure.write_image(output, format="jpg", width=640, height=480)

        if not output.is_file() or output.stat().st_size == 0:
            raise RuntimeError("Plotly/Kaleido did not create a non-empty JPEG")

        if output.read_bytes()[:2] != b"\xff\xd8":
            raise RuntimeError("Plotly/Kaleido output is not a valid JPEG file")

    print(f"Python reporting smoke test passed: {installed_versions}")


if __name__ == "__main__":
    main()
