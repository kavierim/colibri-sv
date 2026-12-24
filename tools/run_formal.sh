#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
#
# Ancillary repository file (not Covered Source). RTL is under CERN-OHL-W; see NOTICE.
# Run SymbiYosys formal proofs under fv/formal/.

set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

OUT="${OUT_DIR:-build/formal}"
mkdir -p "$OUT"

pass=0
fail=0
for sby_file in fv/formal/*.sby; do
  name="$(basename "$sby_file" .sby)"
  echo "=== SBY ${name} ==="
  sby_dir="$(dirname "$sby_file")"
  sby_base="$(basename "$sby_file")"
  if (cd "$sby_dir" && sby -f --prefix "${ROOT}/${OUT}/${name}" "$sby_base"); then
    echo "PASS ${name}"
    pass=$((pass + 1))
  else
    echo "FAIL ${name}"
    fail=$((fail + 1))
  fi
done

echo
echo "Summary: ${pass} passed, ${fail} failed, $((pass + fail)) total"
[[ $fail -eq 0 ]]
