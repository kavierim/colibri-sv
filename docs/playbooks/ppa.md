# Lattice ECP5 PPA benchmarks

Timing-driven synthesis and place-and-route numbers for representative `colibri-sv` modules using Yosys 0.69 (`read_slang` + `synth_ecp5`) and `nextpnr-ecp5` targeting **`LFE5U-85F-6BG756C`** (`--freq 100`).

## Reproduce

Activate `oss-cad-suite` (containing `yosys` and `nextpnr-ecp5`), then run from the repository root:

```sh
source /path/to/oss-cad-suite/environment
python3 tools/ppa_report.py
```

Pass `--no-pnr` for synthesis-only counts or `--freq <MHz>` to change the target clock.

## Results (`LFE5U-85F-6BG756C`)

| Module | Config | LUT4 | FF | EBR (DP16KD) | Fmax (MHz) |
| --- | --- | ---: | ---: | ---: | ---: |
| `pulse_stretcher` | g_LENGTH=2 | 1 | 2 | 0 | 760.5 |
| `arbiter` | g_NUM_INPUTS=4 | 31 | 8 | 0 | 232.4 |
| `crc` | defaults | 884 | 156 | 0 | 80.8 |
| `fifo` | g_NUM_WORDS=4, 8b | 237 | 104 | 0 | 136.3 |
| `cc_fifo` | defaults | 94 | 90 | 0 | 113.4 |
| `packetizer` | defaults | 123 | 85 | 0 | 102.4 |
| `interleaver` | 3x32b | 313 | 156 | 0 | 76.9 |
| `deinterleaver` | 3x32b | 76 | 40 | 0 | 85.3 |
| `packet_demux` | defaults | 137 | 49 | 0 | 87.1 |

`LUT4` counts Yosys `LUT4` cells (carry `CCU2C` cells excluded); `Fmax` is the minimum routed clock frequency reported by `nextpnr-ecp5`. Shallow default FIFOs map to flip-flops rather than DP16KD EBR.
