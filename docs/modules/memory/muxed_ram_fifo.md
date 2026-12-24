---
type: Module
title: muxed_ram_fifo
description: Multi-channel TDM FIFO sharing one simple dual-port RAM.
tags: [domain:memory, module:muxed_ram_fifo]
status: draft
resource: src/memory/muxed_ram_fifo.sv
model: sysml://Colibri::Memory::muxed_ram_fifo
provenance:
  upstream_path: gitlab.com/colibri-cern/colibri
  pinned_commit: 9bbe453
---
# Purpose
Shares a single `simple_dpram` across `g_NUM_CHANNELS` FIFOs via TDM on `clk_ram_i = g_NUM_CHANNELS * clk_i`.

# When to use
Use when aggregating multiple shallow channel FIFOs into one RAM block.

# Schema
Parameters: `g_NUM_WORDS`, `g_DATA_WIDTH`, `g_NUM_CHANNELS`, `g_ENABLE_FWFT`, `g_IMPL_STYLE`. Ports: `clk_i`, `clk_ram_i`, `reset_i`, packed `data_i`/`q_o`/`usedw_o`, `wrreq_i`, `rdreq_i`, `empty_o`, `full_o`.

# Behaviour
Instantiates `g_NUM_CHANNELS` `ram_fifo_ctrl` instances with `g_ENABLE_CDC = 0` and time-division multiplexes their RAM requests onto one `simple_dpram`. Vector ports are packed for Verilator 5.020 compatibility, and channel 0 taps `mux_from[0]` directly so its read data aligns with `empty_o[0]` on the same `clk_i` cycle as channels `1..g_NUM_CHANNELS-1`.

# Integration
- RTL path: `src/memory/muxed_ram_fifo.sv`.

# Examples
See `sim/memory/muxed_ram_fifo_tb.sv`.

# Verification
| Self-checking TB | Path | FV |
| --- | --- | --- |
| yes | `sim/memory/muxed_ram_fifo_tb.sv` | — |

# Agent notes
- Edit `sysml/parts/memory/muxed_ram_fifo.sysml` before RTL.

# Related
- [ram_fifo_ctrl](/modules/memory/ram_fifo_ctrl.md)
- [channel_bond_opt](/modules/proto/aurora_64b66b/channel_bond_opt.md)
