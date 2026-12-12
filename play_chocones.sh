#!/usr/bin/env bash
set -euo pipefail
script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$script_dir"
godot_bin=""
candidates=()

if [[ -n "${GODOT_BIN:-}" ]]; then
  if [[ "$GODOT_BIN" == */* ]]; then
    candidates+=("$GODOT_BIN")
  else
    resolved_bin="$(command -v -- "$GODOT_BIN" || true)"
    [[ -n "$resolved_bin" ]] && candidates+=("$resolved_bin")
  fi
else
  candidates+=("$script_dir/godot-bin/Godot_v4.6-stable_linux.x86_64")
  candidates+=("/tmp/godot46/Godot_v4.6-stable_linux.x86_64")
  godot4_bin="$(command -v godot4 || true)"
  godot_bin_path="$(command -v godot || true)"
  [[ -n "$godot4_bin" ]] && candidates+=("$godot4_bin")
  [[ -n "$godot_bin_path" ]] && candidates+=("$godot_bin_path")
fi

found_versions=()
for candidate in "${candidates[@]}"; do
  [[ -x "$candidate" ]] || continue
  version_output="$("$candidate" --version 2>/dev/null || true)"
  if [[ "$version_output" =~ ^([0-9]+)\.([0-9]+) ]]; then
    major="${BASH_REMATCH[1]}"
    minor="${BASH_REMATCH[2]}"
    found_versions+=("$candidate ($version_output)")
    if (( major > 4 || (major == 4 && minor >= 6) )); then
      godot_bin="$candidate"
      break
    fi
  fi
done

if [[ -z "$godot_bin" ]]; then
  printf 'Godot 4.6 or newer was not found.\n' >&2
  if ((${#found_versions[@]})); then
    printf 'Detected: %s\n' "${found_versions[*]}" >&2
  fi
  printf 'Install Godot 4.6+ or set GODOT_BIN to its executable.\n' >&2
  exit 127
fi
exec "$godot_bin" --path "$script_dir" "$@"
