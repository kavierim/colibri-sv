<!--
SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland

Ancillary repository file (not Covered Source). RTL is under CERN-OHL-W; see NOTICE.
-->

# Colibri SystemVerilog - Open RTL for Avalon-ST and AXI-Stream packet blocks

[![Verilator](https://github.com/kavierim/colibri-sv/actions/workflows/verilator.yml/badge.svg)](https://github.com/kavierim/colibri-sv/actions/workflows/verilator.yml)
[![ASIC synth](https://github.com/kavierim/colibri-sv/actions/workflows/asic-synth.yml/badge.svg)](https://github.com/kavierim/colibri-sv/actions/workflows/asic-synth.yml)
[![Formal (SBY)](https://github.com/kavierim/colibri-sv/actions/workflows/formal.yml/badge.svg)](https://github.com/kavierim/colibri-sv/actions/workflows/formal.yml)

**colibri-sv** is an unofficial SystemVerilog RTL port of the CERN [colibri](https://gitlab.com/colibri-cern/colibri) VHDL library. It provides reusable packet and stream blocks (Avalon-ST, AXI-Stream subset), memories, bus adapters, and related IP for Verilator simulation and an ASIC synthesis smoke check with Yosys. CERN has not endorsed this port. Sources are pinned to upstream commit [`9bbe453`](https://gitlab.com/colibri-cern/colibri/-/commit/9bbe4538f2e6562212690cea3fa73ddb61c6adaa).

## Overview

CERN colibri is a VHDL component library aimed at FPGA and ASIC designs. This repository translates that library to SystemVerilog so free EDA flows—especially Verilator 5 and Yosys `read_slang`—can compile and check the same style of stream/packet datapath without a proprietary simulator.

Use it when you need Avalon-ST or AXI-Stream–oriented RTL (FIFOs, CRC, width converters, header/packet helpers, Wishbone bridges, and related blocks) under CERN-OHL-W, with self-checking testbenches and optional Python behavioral models.

```mermaid
flowchart LR
  subgraph Datapath["Packet / Stream Building Blocks (src/)"]
    IN["Avalon-ST / AXI-Stream"] --> CONV["avst_to_axis / axis_to_avst"]
    IN --> INT["interleaver / arbiter"]
    INT --> PROC["crc / header_add / packetizer"]
    PROC --> MEM["fifo / cc_fifo / muxed_ram_fifo / packet_cc_ram_fifo"]
    MEM --> OUT["packet_demux / deinterleaver"]
    MEM --> SER["aurora_tx / aurora_rx / aurora_opt_rx"]
  end
  subgraph Checks["Verification & Packaging"]
    V["Verilator 5 (99 TBs + SVA)"]
    Y["Yosys read_slang (99 modules)"]
    M["Python model/ (pytest)"]
    P["colibri.f / Bender.yml / colibri.core"]
  end
  Datapath --> Checks
```

## Key features

- SystemVerilog RTL under `src/` (111 files in `colibri.f`), organized by domain (common, memory, packet, interfaces, comms, and others)
- Avalon-ST and AXI-Stream subset adapters and packet/stream building blocks
- Self-checking Verilator 5 regression (99 testbenches): `./verilator/run_all.sh`
- ASIC synthesis smoke via Yosys (`read_slang` + generic `synth`, 99 modules): `tools/synth_asic.py`
- Integration manifests: [`colibri.f`](colibri.f), [Bender](https://github.com/pulp-platform/bender) [`Bender.yml`](Bender.yml), FuseSoC [`colibri.core`](colibri.core)
- Behavioral Python models under `model/` (`uv run pytest`)
- SysML v2 structural model under `sysml/`; module docs under [`docs/`](docs/index.md)

## Architecture / tech stack

| Layer | Role |
| --- | --- |
| `src/` | SystemVerilog modules and packages (`colibri_*` package names) |
| `sim/` | Self-checking `*_tb.sv` testbenches |
| `fv/` | SystemVerilog assertions |
| `verilator/` | File lists and `run_all.sh` regression |
| `tools/synth_asic.py` | Yosys ASIC smoke (generic `synth`, not FPGA `synth_*`) |
| `model/` | Python behavioral models (`colibri_model/`) via [uv](https://github.com/astral-sh/uv) |
| `sysml/` | SysML v2 parts (edit before matching RTL) |
| `docs/` | Module catalog, playbooks, packages |

Naming and VHDL→SV rules: [`CONVENTIONS.md`](CONVENTIONS.md). Packaging details: [package managers](docs/playbooks/package-managers.md).

## Quickstart / installation

### Verilator simulation

Requires Verilator 5 (`--timing` and `--assert`).

Try a single block in seconds (`pulse_stretcher` + bound SVA checker):

```sh
verilator --timing --binary --assert -Wno-DECLFILENAME -Wno-MULTITOP \
  --top pulse_stretcher_tb -Mdir obj_dir/pulse_stretcher_tb \
  -f verilator/colibri.f -f verilator/files/common.f \
  sim/common/pulse_stretcher_tb.sv fv/common/pulse_stretcher_sva.sv
./obj_dir/pulse_stretcher_tb/Vpulse_stretcher_tb
```

Expected output:

```text
PASS pulse_stretcher_tb
- sim/common/pulse_stretcher_tb.sv:111: Verilog $finish
```

Run the full regression across all 99 `sim/**/*_tb.sv` testbenches from the repository root:

```sh
sudo apt install verilator
./verilator/run_all.sh
```

The script exits 0 only when every test passes. GitHub Actions (`verilator.yml`) runs the same script.

### cocotb example (Python / Verilator)

A minimal cocotb 2.x example lives under [`examples/cocotb/`](examples/cocotb/):

```sh
source /path/to/oss-cad-suite/environment
cd examples/cocotb
make
```

### Behavioral models (Python / uv)

```sh
cd model
uv run pytest
```

See [model playbook](docs/playbooks/model.md).

### ASIC synthesis smoke (Yosys)

Install [oss-cad-suite](https://github.com/YosysHQ/oss-cad-suite-build) (CI pins release `20260930` / linux-x64), activate it, then from the repository root:

```sh
source /path/to/oss-cad-suite/environment
python3 tools/synth_asic.py
```

Details and accepted exceptions: [ASIC synthesis smoke](docs/playbooks/asic-synth.md).

This is a smoke check, not a Liberty- or SRAM-mapped signoff. Accepted exceptions:

- Yosys does not strip `// xilinx translate_off` comments, so `get_compiler()` stays `AUTO` and `true_dpram` uses the behavioral model.
- Memories may map to flip-flops rather than RAM macros.
- Files with no module (for example `src/fileio/binaryio.sv`) are not synthesised as tops.

## Benchmarks (Lattice ECP5 PPA)

Out-of-context (OOC) synthesis and timing-driven place-and-route via Yosys 0.69 (`read_slang` + `synth_ecp5`) and `nextpnr-ecp5` targeting **`LFE5U-85F-6BG756C`** (`--freq 100`). Each DUT is wrapped in registered input/output shift/capture flip-flops (`in_sr -> DUT -> out_q -> ^obs_o`) so `Core Fmax` reflects routed FF-to-FF paths rather than unconstrained package-spanning I/O routing. Reproduce with `python3 tools/ppa_report.py` (see [`docs/playbooks/ppa.md`](docs/playbooks/ppa.md)).

| Module | Config | LUT4 | FF | EBR (DP16KD) | Core Fmax (MHz) |
| --- | --- | ---: | ---: | ---: | ---: |
| `pulse_stretcher` | g_LENGTH=2 | 1 | 2 | 0 | 629.3 |
| `arbiter` | g_NUM_INPUTS=4 | 31 | 8 | 0 | 207.9 |
| `crc` | defaults | 884 | 156 | 0 | 93.3 |
| `fifo` | g_NUM_WORDS=4, 8b | 237 | 104 | 0 | 145.6 |
| `fifo` | 1024x32b (LUT RAM) | 2353 | 128 | 0 | 69.6 |
| `cc_ram_fifo` | 1024x32b (BRAM) | 224 | 128 | 2 | 86.9 |
| `cc_fifo` | defaults | 94 | 90 | 0 | 106.6 |
| `packetizer` | defaults | 123 | 85 | 0 | 99.9 |
| `interleaver` | 3x32b, REG=0 | 313 | 156 | 0 | 109.0 |
| `interleaver` | 3x32b, REG=1 | 600 | 270 | 0 | 107.2 |
| `deinterleaver` | 3x32b | 76 | 40 | 0 | 232.6 |
| `packet_demux` | defaults | 137 | 49 | 0 | 190.9 |

*`LUT4` / `FF` / `EBR` are pure DUT counts before wrapping (`LUT4` excludes carry `CCU2C` cells). `Core Fmax` is the minimum routed clock frequency reported by `nextpnr-ecp5` (the `629.3 MHz` ceiling on `pulse_stretcher` is the ECP5 wrapper shift-register FF-to-FF limit). Deep `fifo` stays in LUT RAM due to write-through bypass, while `cc_ram_fifo` infers **2 × `DP16KD`** (10.5× fewer LUT4s).*

## Formal verification (SymbiYosys)

Run unbounded **k-induction (`prove`)** and **reachability (`cover`)** proofs with SymbiYosys (`sby` + `smtbmc yices`, `read_slang` frontend):

```sh
source /path/to/oss-cad-suite/environment
bash tools/run_formal.sh
```

| Proof | Key properties proved (`prove` + `cover`) | Status |
| --- | --- | --- |
| `fv/formal/pulse_stretcher.sby` | Reset clears output; pulse stretches for exactly `g_LENGTH` cycles; retrigger & idle | PASS |
| `fv/formal/edge_detect.sby` | Rising edge pulses; falling edge & stable input stay low | PASS |
| `fv/formal/arbiter.sby` | One-hot priority invariant; `$onehot0` mutual exclusion; hold & handover on drop | PASS |
| `fv/formal/fifo.sby` | Bounded pointers/occupancy; exact empty/full flags; +1/-1/0 `usedw_o` transitions | PASS |

CI runs the same script in [`.github/workflows/formal.yml`](.github/workflows/formal.yml). Details: [`docs/playbooks/formal.md`](docs/playbooks/formal.md).

## Usage / example

**Pull RTL into a Verilator project** using one of:

- [`colibri.f`](colibri.f) — full `src/` compile order and `+incdir+src`
- Domain file lists under `verilator/files/` (see [getting started](docs/playbooks/getting-started.md))
- Bender package `colibri-sv` (`0.2.1`) or FuseSoC core `kavierim:colibri:sv:0.2.1`

Import packages as needed:

```systemverilog
import colibri_utils::*;
import colibri_types::*;
```

Pick modules from the [module catalog](docs/modules/index.md). Stream adapters and packet blocks assume Avalon-ST / AXI-Stream macros from `colibri_types`; see [stream interfaces](docs/playbooks/stream-interfaces.md).

**Confirm the tree still matches CI:**

```sh
./verilator/run_all.sh
# optional, with oss-cad-suite on PATH:
python3 tools/synth_asic.py
```

## Licence

CERN-OHL-W-2.0. The text is [`LICENSES/CERN-OHL-W-2.0.txt`](LICENSES/CERN-OHL-W-2.0.txt). [`NOTICE`](NOTICE) records the modification and the source location. Release history: [`CHANGELOG.md`](CHANGELOG.md). Bundle changelog: [`docs/log.md`](docs/log.md).

## Documentation

Canonical module and package documentation is published at **[kavierim.github.io/colibri-sv](https://kavierim.github.io/colibri-sv/)** (built from [`docs/`](docs/index.md); [`llms.txt`](https://kavierim.github.io/colibri-sv/llms.txt)). Coding agents should start from [`AGENTS.md`](AGENTS.md).

- [Bundle index](docs/index.md)
- [Playbooks](docs/playbooks/index.md)
- [Getting started](docs/playbooks/getting-started.md)
- [Behavioral models](docs/playbooks/model.md) (`model/`)
- [ASIC synthesis smoke](docs/playbooks/asic-synth.md) (Yosys generic `synth`)
- [Module catalog](docs/modules/index.md)
- [Packages](docs/packages/index.md)
- [SysML playbook](docs/playbooks/sysml.md) — check with `uv run python tools/check_sysml_ssot.py`

## Layout

| Path | Contents |
| --- | --- |
| `src/` | RTL and packages |
| `sim/` | Self-checking testbenches |
| `fv/` | SystemVerilog assertions |
| `docs/` | Module and package documentation |
| `model/` | Behavioral Python models (`colibri_model/`) and shared kernel |
| `sysml/` | SysML v2 structural model (`parts/`), requirement stubs, library index |
| `colibri.f`, `Bender.yml`, `colibri.core` | Integration manifests |
| `tools/gen_packaging.py` | Regenerates those manifests from `verilator/files/` |
| `tools/check_sysml_ssot.py` | SysML / RTL / docs agreement check |
| `tools/synth_asic.py` | Yosys ASIC smoke |
| `tools/ppa_report.py` | Lattice ECP5 LUT4 / FF / EBR / Fmax benchmark |
| `tools/run_formal.sh` | SymbiYosys (`sby`) formal proofs (`fv/formal/*.sby`) |
| `verilator/run_all.sh` | Full regression |

## CERN upstream (colibri)

| Resource | Link |
| --- | --- |
| Official GitLab repository | [gitlab.com/colibri-cern/colibri](https://gitlab.com/colibri-cern/colibri) |
| CERN GitLab mirror | [gitlab.cern.ch/colibri/colibri](https://gitlab.cern.ch/colibri/colibri) |
| Project documentation | [colibri.docs.cern.ch](https://colibri.docs.cern.ch) |
| CERN Open Hardware Repository | [ohwr.org](https://ohwr.org/) (upstream registers via `.ohwr.yaml`; see the GitLab repo) |
