#!/bin/bash
# First run sets up only this project's Python environment.
set -eu
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:/Library/Frameworks/Python.framework/Versions/3.12/bin:$PATH"
if [ ! -x .venv/bin/python ]; then
    if ! command -v python3.12 >/dev/null; then
        echo "Install Python 3.12, then run Designer.command again. See README.md."
        exit 1
    fi
    python3.12 -m venv .venv
fi
if ! .venv/bin/python -c 'import jsbsim, numpy, yaml, pygame, aerosandbox, neuralfoil, trimesh, mapbox_earcut' 2>/dev/null; then
    .venv/bin/python -m pip install -r requirements-runtime.txt ./builder
fi
exec .venv/bin/python designer.py "$@"
