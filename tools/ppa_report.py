#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
#
# Ancillary repository file (not Covered Source). RTL is under CERN-OHL-W; see NOTICE.
#
# Synthesize selected colibri-sv modules for Lattice ECP5 (LFE5U-85F-6BG756C)
# using Yosys (read_slang + synth_ecp5) and nextpnr-ecp5 to report LUT4, FF,
# EBR (DP16KD), and routed Fmax.

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

DEFAULT_MODULES = [
    ("pulse_stretcher", "src/common/pulse_stretcher.sv", "g_LENGTH=2"),
    ("arbiter", "src/pipes/arbiter.sv", "g_NUM_INPUTS=4"),
    ("crc", "src/comms/crc.sv", "defaults"),
    ("fifo", "src/memory/fifo.sv", "g_NUM_WORDS=4, 8b"),
    ("cc_fifo", "src/memory/cc_fifo.sv", "defaults"),
    ("packetizer", "src/comms/packetizer.sv", "defaults"),
    ("interleaver", "src/packet/interleaver.sv", "3x32b"),
    ("deinterleaver", "src/packet/deinterleaver.sv", "3x32b"),
    ("packet_demux", "src/packet/packet_demux.sv", "defaults"),
]


def load_rtl_files() -> list[str]:
    files: list[str] = []
    for raw in (ROOT / "colibri.f").read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or line.startswith("+") or line.startswith("//"):
            continue
        if line.endswith(".sv"):
            files.append(line)
    return files


def count_cells(json_path: Path) -> tuple[int, int, int]:
    data = json.loads(json_path.read_text(encoding="utf-8"))
    luts = ffs = ebr = 0
    for mod in data.get("modules", {}).values():
        for cell in mod.get("cells", {}).values():
            ctype = cell.get("type", "")
            if ctype == "LUT4":
                luts += 1
            elif ctype.startswith("TRELLIS_FF"):
                ffs += 1
            elif ctype == "DP16KD":
                ebr += 1
    return luts, ffs, ebr


def parse_fmax(log: str) -> str:
    matches = re.findall(r"Max frequency for clock[^:]*:\s*([0-9.]+)\s*MHz", log)
    if not matches:
        return "n/a"
    return f"{min(float(m) for m in matches):.1f}"


def run_module(top: str, rtl: list[str], out_dir: Path, freq: int, skip_pnr: bool) -> dict[str, str]:
    json_path = out_dir / f"{top}.json"
    ys_cmd = (
        f"read_slang --single-unit --top {top} -I src -DSYNTHESIS {' '.join(rtl)}; "
        f"synth_ecp5 -top {top} -json {json_path}"
    )
    proc = subprocess.run(
        ["yosys", "-q", "-p", ys_cmd],
        cwd=ROOT,
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0 or not json_path.is_file():
        (out_dir / f"{top}.yosys.log").write_text(proc.stdout + proc.stderr, encoding="utf-8")
        return {"lut4": "ERR", "ff": "ERR", "ebr": "ERR", "fmax": "ERR"}

    luts, ffs, ebr = count_cells(json_path)
    fmax = "n/a"
    if not skip_pnr:
        pnr = subprocess.run(
            [
                "nextpnr-ecp5",
                "--85k",
                "--package", "CABGA756",
                "--speed", "6",
                "--json", str(json_path),
                "--freq", str(freq),
                "--timing-allow-fail",
                "--textcfg", str(out_dir / f"{top}.config"),
            ],
            cwd=ROOT,
            capture_output=True,
            text=True,
        )
        log = pnr.stdout + pnr.stderr
        (out_dir / f"{top}.pnr.log").write_text(log, encoding="utf-8")
        if pnr.returncode == 0:
            fmax = parse_fmax(log)
        elif "maximum number of I/O" in log or "exceeds" in log:
            fmax = "n/a (I/O)"
        else:
            fmax = "n/a"

    return {"lut4": str(luts), "ff": str(ffs), "ebr": str(ebr), "fmax": fmax}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-dir", type=Path, default=ROOT / "build" / "ppa-ecp5")
    ap.add_argument("--freq", type=int, default=100)
    ap.add_argument("--no-pnr", action="store_true")
    args = ap.parse_args()

    args.out_dir.mkdir(parents=True, exist_ok=True)
    rtl = load_rtl_files()

    print("| Module | Config | LUT4 | FF | EBR (DP16KD) | Fmax (MHz) |")
    print("| --- | --- | ---: | ---: | ---: | ---: |")
    errors = 0
    for top, _path, cfg in DEFAULT_MODULES:
        res = run_module(top, rtl, args.out_dir, args.freq, args.no_pnr)
        if res["lut4"] == "ERR":
            errors += 1
        print(f"| `{top}` | {cfg} | {res['lut4']} | {res['ff']} | {res['ebr']} | {res['fmax']} |")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
