# sm_bedgraphtobigwig container fixture

## Intended Use

Verify that the candidate runtime exposes the commands or Python imports needed
by the production rules assigned to sm_bedgraphtobigwig.

## Usage

Run this fixture with Snakemake, selecting either Conda or Apptainer deployment
and providing resultdir and container configuration values.

## Workflow

The fixture runs containers/sm_bedgraphtobigwig/smoke-test.sh and writes passed.txt. The
accepted output is expected/passed.txt.

## Limitations

This installation fixture does not reproduce database-dependent scientific
behavior. Tool-specific synthetic databases and accepted scientific outputs
must be added before broad production approval when applicable.
