#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
#
# Ancillary repository file (not Covered Source). RTL is under CERN-OHL-W; see NOTICE.
#
# Out-of-context (OOC) Lattice ECP5 benchmark for selected colibri-sv modules.
# Synthesizes each DUT with Yosys (read_slang + synth_ecp5) to count pure DUT
# LUT4 / FF / EBR (DP16KD) cells, then wraps the synthesized netlist in a
# registered harness (shift-register input FFs -> DUT -> capture FFs -> comb
# parity obs_o) so nextpnr-ecp5 measures routed core Fmax without artificial
# package-spanning I/O routing.

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

DEFAULT_MODULES = [
    ("pulse_stretcher", "g_LENGTH=2", []),
    ("arbiter", "g_NUM_INPUTS=4", []),
    ("crc", "defaults", []),
    ("fifo", "g_NUM_WORDS=4, 8b", []),
    ("fifo", "1024x32b (LUT RAM)", ["-G", "g_NUM_WORDS=1024", "-G", "g_INPUT_WIDTH=32", "-G", "g_OUTPUT_WIDTH=32"]),
    ("cc_ram_fifo", "1024x32b (BRAM)", ["-G", "g_NUM_WORDS=1024", "-G", "g_INPUT_WIDTH=32", "-G", "g_OUTPUT_WIDTH=32"]),
    ("cc_fifo", "defaults", []),
    ("packetizer", "defaults", []),
    ("interleaver", "3x32b, REG=0", ["-G", "g_REGISTER_DATAPATH=0"]),
    ("interleaver", "3x32b, REG=1", ["-G", "g_REGISTER_DATAPATH=1"]),
    ("deinterleaver", "3x32b", []),
    ("packet_demux", "defaults", []),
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


def is_clock_port(name: str) -> bool:
    low = name.lower()
    return low in {"clk_i", "wrclk_i", "rdclk_i", "clk", "clock", "write_clock", "read_clock"}


def port_clock(port: str, clocks: list[str]) -> str:
    if len(clocks) == 1:
        return clocks[0]
    low = port.lower()
    for c in clocks:
        cl = c.lower()
        if ("rd" in cl or "read" in cl) and (
            low.startswith(("rd", "read", "q_", "empty", "valid")) or low in {"q_o", "empty_o", "full_o"}
        ):
            return c
        if ("wr" in cl or "write" in cl) and (
            low.startswith(("wr", "write", "data", "full", "reset"))
        ):
            return c
    return clocks[0]


def write_ooc_wrapper(top: str, dut_json: Path, wrap_path: Path) -> list[str]:
    data = json.loads(dut_json.read_text(encoding="utf-8"))
    mod = data["modules"][top]
    ports = mod.get("ports", {})

    clocks = [name for name, info in ports.items() if info["direction"] == "input" and is_clock_port(name)]
    if not clocks:
        clocks = ["clk_i"]

    in_by_clk: dict[str, list[tuple[str, int]]] = {c: [] for c in clocks}
    out_by_clk: dict[str, list[tuple[str, int]]] = {c: [] for c in clocks}
    for name, info in ports.items():
        if name in clocks:
            continue
        width = len(info["bits"])
        c = port_clock(name, clocks)
        if info["direction"] == "input":
            in_by_clk[c].append((name, width))
        elif info["direction"] == "output":
            out_by_clk[c].append((name, width))

    lines = [
        f"module {top}_ooc (",
        *[f"  input  wire {c}," for c in clocks],
        "  input  wire stim_i,",
        "  output wire obs_o",
        ");",
    ]
    obs_terms: list[str] = []
    dut_conns: list[str] = [f".{c}({c})" for c in clocks]

    for ci, c in enumerate(clocks):
        ins = in_by_clk[c]
        outs = out_by_clk[c]
        in_w = sum(w for _, w in ins)
        out_w = sum(w for _, w in outs)
        if in_w > 0:
            lines.append(f"  (* keep *) reg [{in_w-1}:0] in_sr_{ci};")
            if in_w == 1:
                lines.append(f"  always @(posedge {c}) in_sr_{ci} <= stim_i;")
            else:
                lines.append(f"  always @(posedge {c}) in_sr_{ci} <= {{in_sr_{ci}[{in_w-2}:0], stim_i ^ in_sr_{ci}[{in_w-1}]}};")
            off = 0
            for pname, w in ins:
                hi = off + w - 1
                dut_conns.append(f".\\{pname} (in_sr_{ci}[{hi}:{off}])")
                off += w
        if out_w > 0:
            lines.append(f"  wire [{out_w-1}:0] dut_out_{ci};")
            lines.append(f"  (* keep *) reg [{out_w-1}:0] out_q_{ci};")
            lines.append(f"  always @(posedge {c}) out_q_{ci} <= dut_out_{ci};")
            obs_terms.append(f"(^out_q_{ci})")
            off = 0
            for pname, w in outs:
                hi = off + w - 1
                dut_conns.append(f".\\{pname} (dut_out_{ci}[{hi}:{off}])")
                off += w

    lines.append(f"  {top} dut (")
    lines.append(",\n".join(f"    {dc}" for dc in dut_conns))
    lines.append("  );")
    obs_expr = " ^ ".join(obs_terms) if obs_terms else "1'b0"
    lines.append(f"  assign obs_o = {obs_expr};")
    lines.append("endmodule")

    # Blackbox declaration lets Yosys synthesize the wrapper alone without
    # touching or re-running abc9 on the already-mapped DUT netlist.
    bb = [f"(* blackbox *) module {top} ("]
    bb_ports: list[str] = [f"  input wire {c}" for c in clocks]
    for name, info in ports.items():
        if name in clocks:
            continue
        w = len(info["bits"])
        rng = f"[{w-1}:0] " if w > 1 else ""
        bb_ports.append(f"  {info['direction']} wire {rng}\\{name} ")
    bb.append(",\n".join(bb_ports))
    bb.append(");")
    bb.append("endmodule")

    wrap_path.write_text("\n".join(lines + [""] + bb) + "\n", encoding="utf-8")
    return clocks


def parse_fmax(log: str) -> str:
    matches = re.findall(r"Max frequency for clock[^:]*:\s*([0-9.]+)\s*MHz", log)
    if not matches:
        return "n/a"
    return f"{min(float(m) for m in matches):.1f}"


def run_module(top: str, tag: str, extra_args: list[str], rtl: list[str], out_dir: Path, freq: int, skip_pnr: bool) -> dict[str, str]:
    dut_json = out_dir / f"{tag}.dut.json"
    ooc_sv = out_dir / f"{tag}_ooc.sv"
    ooc_json = out_dir / f"{tag}.ooc.json"
    extra = " ".join(extra_args)

    # 1) Synthesize pure DUT for exact resource counts.
    ys_dut = (
        f"read_slang --single-unit --top {top} {extra} -I src -DSYNTHESIS {' '.join(rtl)}; "
        f"synth_ecp5 -top {top} -json {dut_json}"
    )
    proc = subprocess.run(["yosys", "-q", "-p", ys_dut], cwd=ROOT, capture_output=True, text=True)
    if proc.returncode != 0 or not dut_json.is_file():
        (out_dir / f"{tag}.yosys.log").write_text(proc.stdout + proc.stderr, encoding="utf-8")
        return {"lut4": "ERR", "ff": "ERR", "ebr": "ERR", "fmax": "ERR"}

    luts, ffs, ebr = count_cells(dut_json)
    fmax = "n/a"
    if not skip_pnr:
        # 2) Synthesize the wrapper alone against a DUT blackbox, then merge the
        #    already-mapped DUT netlist in Python so DUT cells are never re-synthesized.
        write_ooc_wrapper(top, dut_json, ooc_sv)
        wrap_json = out_dir / f"{tag}.wrap.json"
        merged_json = out_dir / f"{tag}.merged.json"
        ys_wrap = f"read_verilog -sv {ooc_sv}; synth_ecp5 -top {top}_ooc -json {wrap_json}"
        wp = subprocess.run(["yosys", "-q", "-p", ys_wrap], cwd=ROOT, capture_output=True, text=True)
        if wp.returncode != 0 or not wrap_json.is_file():
            (out_dir / f"{tag}.wrap.log").write_text(wp.stdout + wp.stderr, encoding="utf-8")
            return {"lut4": str(luts), "ff": str(ffs), "ebr": str(ebr), "fmax": "ERR(wrap)"}

        wdata = json.loads(wrap_json.read_text(encoding="utf-8"))
        ddata = json.loads(dut_json.read_text(encoding="utf-8"))
        wdata["modules"].pop(top, None)
        wdata["modules"].update(ddata["modules"])
        merged_json.write_text(json.dumps(wdata), encoding="utf-8")

        ys_flat = f"read_json {merged_json}; hierarchy -top {top}_ooc; flatten; opt_clean; write_json {ooc_json}"
        fp = subprocess.run(["yosys", "-q", "-p", ys_flat], cwd=ROOT, capture_output=True, text=True)
        if fp.returncode != 0 or not ooc_json.is_file():
            (out_dir / f"{tag}.wrap.log").write_text(fp.stdout + fp.stderr, encoding="utf-8")
            return {"lut4": str(luts), "ff": str(ffs), "ebr": str(ebr), "fmax": "ERR(wrap)"}

        pnr = subprocess.run(
            [
                "nextpnr-ecp5",
                "--85k",
                "--package", "CABGA756",
                "--speed", "6",
                "--json", str(ooc_json),
                "--freq", str(freq),
                "--timing-allow-fail",
                "--textcfg", str(out_dir / f"{tag}.config"),
            ],
            cwd=ROOT,
            capture_output=True,
            text=True,
        )
        log = pnr.stdout + pnr.stderr
        (out_dir / f"{tag}.pnr.log").write_text(log, encoding="utf-8")
        if pnr.returncode == 0:
            fmax = parse_fmax(log)
        elif "maximum number of I/O" in log or "exceeds" in log or "TRELLIS_IO" in log:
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

    print("| Module | Config | LUT4 | FF | EBR (DP16KD) | Core Fmax (MHz) |")
    print("| --- | --- | ---: | ---: | ---: | ---: |")
    errors = 0
    for idx, (top, cfg, extra_args) in enumerate(DEFAULT_MODULES):
        tag = f"{top}_{idx}"
        res = run_module(top, tag, extra_args, rtl, args.out_dir, args.freq, args.no_pnr)
        if res["lut4"] == "ERR" or res["fmax"].startswith("ERR"):
            errors += 1
        print(f"| `{top}` | {cfg} | {res['lut4']} | {res['ff']} | {res['ebr']} | {res['fmax']} |")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
