#!/usr/bin/env bash
set -euo pipefail
exec python3 "$(dirname "$0")/bootstrap_dependency_track.py" "$@"
