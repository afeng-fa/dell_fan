#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
"$ROOT/scripts/build_app.sh"
open "$ROOT/dist/Dell 风扇转速控制器.app"
