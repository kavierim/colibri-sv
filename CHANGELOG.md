<!--
SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland

Ancillary repository file (not Covered Source). RTL is under CERN-OHL-W; see NOTICE.
-->

# Changelog

Release notes for [colibri-sv](https://github.com/kavierim/colibri-sv). Version numbers track this port, not the upstream CERN colibri VHDL library.

## [0.2.1] - 2026-12-25

Verification, PPA, and CI polish on top of `v0.2.0`.

### Added

- SymbiYosys (`sby` + `smtbmc yices`) formal proofs (`fv/formal/{pulse_stretcher,edge_detect,arbiter,fifo}.sby`, **4/4 PASS** k-induction `prove` + `cover`), runner `tools/run_formal.sh`, and CI `.github/workflows/formal.yml`.
- Lattice ECP5 OOC PPA benchmark `tools/ppa_report.py` (`LFE5U-85F-6BG756C`, registered harness, including `1024×32b` `fifo` LUT RAM vs `cc_ram_fifo` **2 × `DP16KD`** BRAM comparison).
- Minimal `cocotb` 2.x example under `examples/cocotb/` (`test_pulse_stretcher.py`, Verilator backend).

### Fixed

- Verilator 5.032 CI failures: `debouncer_tb` (`g_DEBOUNCE_RATIO(10)`), `loopback_8b10b_tb` (`SIDEEFFECT` temp index), and `cc_ram_fifo_tb` (deterministic overlap window for `bin3`).

### Changed

- Bumped package version to `0.2.1` in `Bender.yml` and `colibri.core`.

## [0.2.0] - 2026-12-24

Sync with upstream CERN colibri commit [`9bbe453`](https://gitlab.com/colibri-cern/colibri/-/commit/9bbe4538f2e6562212690cea3fa73ddb61c6adaa) (Release `2026.10` plus `pulse_stretcher` and FV updates).

### Added

- `common`: `pulse_stretcher` (with TB and SVA), `synchro_stream` (with TB).
- `comms`: `packetizer` (with TB; `g_header_detect_func` mapped to `snk_header_match_i`).
- `memory`: `ram_fifo_ctrl`, `fifo_pump` (with TB), `muxed_ram_fifo` (with TB; packed vector ports).
- `packet`: `packet_demux` (with TB; `g_select_function` mapped to `pipe_hdr_o`/`sel_i`).
- `proto/aurora_64b66b/optimized`: `aurora_opt_rx`, `channel_bond_opt`.
- `colibri_utils`: `advance(int, int)` and `uval#(W)::advance`.

### Changed

- `debouncer`: added `g_WIDTH`, `g_DEBOUNCE_RATIO`, and zero-modulo elaboration check.
- `stream_buffer`: clear `reg_valid` and `skid_valid` on synchronous reset in pipeline mode.
- `synchro_reset`: removed power-up initialization of `sync_chain`.
- `crc`: restart packet CRC calculation from `g_INIT_VAL` whenever `snk_sop` is asserted.
- `fifo`: FWFT prefetches only when `!int_empty && !v_valid`.
- `frequency_counter`: count capture edge (`freq_data + 1`).
- `mmap_fifo_tx`: removed unused `S_ERROR` FSM state.
- `avst_ram_read`: added optional sideband interface (`g_SB_WIDTH`, `sideband_i`, `src_side_o`) and reversed `avst_pipe` indexing to align with `sb_pipe`.
- `interleaver` / `deinterleaver`: added `g_REGISTER_DATAPATH`, defaulted `interleaver.g_INTERLEAVE_WORDS` to `0`, removed combinational ready path on `interleaver` using flat-vector `stream_buffer` (Verilator 5.020 safe), and dropped `a_only_one_src_active` from `interleaver_sva.sv`.
- `cc_ram_fifo`: refactored onto `ram_fifo_ctrl` + `simple_dpram`.
- `packet_cc_fifo`: added `g_USE_DUAL_CLOCKS`, fixed `wrusedp_o`/`rdusedp_o` widths, latched `src_size_o` per packet, and gated SOP reads on `!size_empty`.
- `packet_cc_ram_fifo`: added `free_fifo`, fixed alignment helpers (`eop_snk_addr`, `eop_snk_pad`, `start_src_addr`), widened `src_size_o` to `log2ceil(g_MAX_PACKET_BYTES * g_NUM_PACKETS + 1)`, and fixed exact-RAM-size / single-beat / `src_reset` edge cases.
- `packet_fifo`: thin wrapper around `packet_cc_fifo` (`g_USE_DUAL_CLOCKS = 0`).
- `cc_gearbox_up` / `aurora_rx`: added `g_ELASTIC_FIFO` (`cc_fifo` vs `synchro_stream`) and exposed `g_SH_INVALID_CNT_MAX` on `aurora_rx`.

## [0.1.0] - 2026-09-27

First public release: unofficial SystemVerilog translation of CERN colibri, aimed at Verilator 5 and other free EDA flows.

### RTL

- Complete port of upstream colibri at commit [`3fa7841`](https://gitlab.com/colibri-cern/colibri/-/commit/3fa784121ccea86d9e65b2e0dc08d2a3327f5f2f): common utilities, memory, communications, encoders/decoders, bus and stream interfaces, I/O (UART, SPI, I2C, JTAG), packet and pipe blocks, Aurora 64b/66b protocol stack, mmap FIFO and related misc blocks, and `binaryio`.
- VHDL packages exposed as SystemVerilog packages with a `colibri_` prefix where needed (`colibri_utils`, `colibri_types`, and others); module and port names match upstream where the language allows.
- Translation rules and naming contract documented in [`CONVENTIONS.md`](CONVENTIONS.md).

### Verification

- Self-checking testbenches under `sim/` for all major domains.
- SystemVerilog assertion bind collateral under `fv/` for selected modules.
- Full regression via [`verilator/run_all.sh`](verilator/run_all.sh) (Verilator 5, `--timing` and `--assert`).
- Continuous integration on GitHub Actions (workflow `verilator`).

### Documentation

- In-repository module and package catalog under [`docs/`](docs/index.md), with playbooks for getting started, simulation, stream interfaces, integration, and agent workflow.
- [`AGENTS.md`](AGENTS.md) and [`COMPONENTS.md`](COMPONENTS.md) as entry points for contributors and tooling.

### SysML v2

- Structural model under [`sysml/parts/`](sysml/parts): one part definition per SystemVerilog module. Edit the part before the RTL.
- Requirement identifiers in [`sysml/requirements.sysml`](sysml/requirements.sysml) link to SHALL text in `docs/modules/`. [`counter`](docs/modules/common/counter.md) is the worked example.
- [`tools/check_sysml_ssot.py`](tools/check_sysml_ssot.py) reports divergence between the model, the stubs, and the RTL ports. It does not regenerate files.

### Integration

- [`colibri.f`](colibri.f): full `src/` compile order and `+incdir+src`.
- [`Bender.yml`](Bender.yml): package `colibri-sv` (version 0.1.0).
- [`colibri.core`](colibri.core): FuseSoC core `kavierim:colibri:sv:0.1.0`.
- [`tools/gen_packaging.py`](tools/gen_packaging.py) regenerates the root manifests from `verilator/files/*.f`.

### Licence and provenance

- Covered Source under [CERN-OHL-W-2.0](LICENSES/CERN-OHL-W-2.0.txt); modification and upstream pin recorded in [`NOTICE`](NOTICE).
- This is not an official CERN project; CERN has not endorsed this port.
