#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
SKIP_EXPORT=0

if [[ "${1:-}" == "--skip-export" ]]; then
  SKIP_EXPORT=1
fi

cd "$REPO_ROOT"

if [[ "$SKIP_EXPORT" -eq 0 ]]; then
  mkdir -p build/windows
  HOME="${HOME:-/tmp/godot_home}" godot --headless --path game --import --quit
  HOME="${HOME:-/tmp/godot_home}" godot --headless --path game --export-release "Windows Desktop" ../build/windows/TeyvatRacingClub.exe
  (cd build/windows && rm -f ../TeyvatRacingClub-Windows-x64.zip && (ls *.dll >/dev/null 2>&1 && zip -9 ../TeyvatRacingClub-Windows-x64.zip TeyvatRacingClub.exe *.dll || zip -9 ../TeyvatRacingClub-Windows-x64.zip TeyvatRacingClub.exe))
fi

python3 "$SCRIPT_DIR/generate_installer_art.py"
makensis "$SCRIPT_DIR/installer.nsi"
ls -lh build/windows/TeyvatRacingClub.exe build/TeyvatRacingClub-Windows-x64.zip build/TeyvatRacingClub-Setup.exe
