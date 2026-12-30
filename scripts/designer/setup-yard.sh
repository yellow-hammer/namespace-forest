#!/usr/bin/env bash
set -eu

opm install opm
opm install yard@1.14.0
YARD_OS=$(find "$HOME/.local/share/ovm" -path '*/yard/src/yard.os' 2>/dev/null | head -1)
if [ -z "$YARD_OS" ]; then echo "ERROR: yard.os не найден"; exit 1; fi
echo "YARD_OS=$YARD_OS" >> "$GITHUB_ENV"
