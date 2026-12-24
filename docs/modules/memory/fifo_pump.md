---
type: Module
title: fifo_pump
description: FIFO with TDM pumping over a faster RAM clock.
tags: [domain:memory, module:fifo_pump]
status: draft
resource: src/memory/fifo_pump.sv
model: sysml://Colibri::Memory::fifo_pump
provenance:
  upstream_path: gitlab.com/colibri-cern/colibri
  pinned_commit: 9bbe453
---
# Purpose
Stores wide words in a narrower `fifo` clocked at an integer multiple `clk_ram_i` of `clk_i`.

# When to use
Use to pack wide data paths into narrower RAM primitives when a faster integer-multiple clock is available.

# Schema
Parameters: `g_NUM_WORDS`, `g_DATA_WIDTH`, `g_RAM_WIDTH`, `g_ENABLE_FWFT`, `g_USEDW_WIDTH`. Ports: `reset_i`, `clk_i`, `clk_ram_i`, `data_i`, `wrreq_i`, `rdreq_i`, `q_o`, `usedw_o`, `empty_o`, `full_o`.

# Behaviour
Zero-pads `data_i` to `div_ceil(g_DATA_WIDTH, g_RAM_WIDTH) * g_RAM_WIDTH` and slices/unrolls beats across `clk_ram_i`. `usedw_o` is tied to zero, matching upstream VHDL.

# Integration
- RTL path: `src/memory/fifo_pump.sv`.

# Examples
```systemverilog
fifo_pump #(.g_NUM_WORDS(4), .g_DATA_WIDTH(16), .g_RAM_WIDTH(6)) u_fifo_pump (
  .reset_i(reset), .clk_i(clk), .clk_ram_i(clk_ram),
  .data_i(data), .wrreq_i(wrreq), .rdreq_i(rdreq),
  .q_o(q), .usedw_o(), .empty_o(empty), .full_o(full)
);
```

# Verification
| Self-checking TB | Path | FV |
| --- | --- | --- |
| yes | `sim/memory/fifo_pump_tb.sv` | — |

# Agent notes
- Edit `sysml/parts/memory/fifo_pump.sysml` before RTL.

# Related
- [fifo](/modules/memory/fifo.md)
