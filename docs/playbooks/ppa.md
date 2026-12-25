# Lattice ECP5 PPA benchmarks (OOC registered)

Out-of-context (OOC) synthesis and timing-driven place-and-route numbers for representative `colibri-sv` modules using Yosys 0.69 (`read_slang` + `synth_ecp5`) and `nextpnr-ecp5` targeting **`LFE5U-85F-6BG756C`** (`--freq 100`).

Each DUT is synthesized alone first to record pure `LUT4` / `FF` / `EBR` counts, then wrapped against a blackbox stub in registered input shift-register / output capture flip-flops (`in_sr -> DUT -> out_q -> ^obs_o`) and merged in JSON before flattening and running `nextpnr-ecp5`. This avoids artificial chip-spanning I/O-pin routing so `Core Fmax` measures routed FF-to-FF paths.

## Reproduce

Activate `oss-cad-suite` (containing `yosys` and `nextpnr-ecp5`), then run from the repository root:

```sh
source /path/to/oss-cad-suite/environment
python3 tools/ppa_report.py
```

Pass `--no-pnr` for synthesis-only counts or `--freq <MHz>` to change the target clock.

## Results (`LFE5U-85F-6BG756C`)

| Module | Config | LUT4 | FF | EBR (DP16KD) | Core Fmax (MHz) | Unconstrained I/O Fmax |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| `pulse_stretcher` | g_LENGTH=2 | 1 | 2 | 0 | 629.3 | 760.5 |
| `arbiter` | g_NUM_INPUTS=4 | 31 | 8 | 0 | 207.9 | 232.4 |
| `crc` | defaults | 884 | 156 | 0 | 93.3 | 80.8 |
| `fifo` | g_NUM_WORDS=4, 8b | 237 | 104 | 0 | 145.6 | 136.3 |
| `fifo` | 1024x32b (LUT RAM) | 2353 | 128 | 0 | 69.6 | — |
| `cc_ram_fifo` | 1024x32b (BRAM) | 224 | 128 | 2 | 86.9 | — |
| `cc_fifo` | defaults | 94 | 90 | 0 | 106.6 | 113.4 |
| `packetizer` | defaults | 123 | 85 | 0 | 99.9 | 102.4 |
| `interleaver` | 3x32b, REG=0 | 313 | 156 | 0 | 109.0 | 76.9 |
| `interleaver` | 3x32b, REG=1 | 600 | 270 | 0 | 107.2 | — |
| `deinterleaver` | 3x32b | 76 | 40 | 0 | 232.6 | 85.3 |
| `packet_demux` | defaults | 137 | 49 | 0 | 190.9 | 87.1 |

`LUT4` counts Yosys `LUT4` cells (carry `CCU2C` cells excluded); `Core Fmax` is the minimum routed clock frequency reported by `nextpnr-ecp5`. The `629.3 MHz` ceiling on `pulse_stretcher` is the ECP5 wrapper shift-register FF-to-FF limit. Deep `fifo` stays in LUT RAM due to write-through bypass, while `cc_ram_fifo` (`simple_dpram`-backed) infers **2 × `DP16KD`** (10.5× fewer LUT4s).
