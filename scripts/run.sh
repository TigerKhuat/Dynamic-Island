#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
bash scripts/build.sh "${1:-debug}"
open dist/Notch.app
