#!/bin/zsh
set -e
cd "${0:A:h}"
.venv/bin/python scripts/build_native_app.py
