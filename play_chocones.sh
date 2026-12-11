#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
exec ./godot-bin/Godot_v4.6-stable_linux.x86_64 --path . "$@"
