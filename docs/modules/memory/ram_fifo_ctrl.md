---
type: Module
title: ram_fifo_ctrl
description: Dual- or single-clock FIFO controller for external simple dual-port RAM.
tags: [domain:memory, module:ram_fifo_ctrl]
status: draft
resource: src/memory/ram_fifo_ctrl.sv
model: sysml://Colibri::Memory::ram_fifo_ctrl
provenance:
  upstream_path: gitlab.com/colibri-cern/colibri
  pinned_commit: 9bbe453
---
# Purpose
Implements FIFO pointers, CDC gray-code crossing, status flags, and optional FWFT logic around an external RAM.

# When to use
Used internally by `cc_ram_fifo` and `muxed_ram_fifo`, or directly with a custom RAM macro.

# Schema
Parameters: `g_NUM_WORDS`, `g_INPUT_WIDTH`, `g_OUTPUT_WIDTH`, `g_ENABLE_FWFT`, `g_INPUT_USEDW_WIDTH`, `g_OUTPUT_USEDW_WIDTH`, `g_ENABLE_CDC`, `g_IMPL_STYLE`. Ports: FIFO write/read interfaces plus RAM interface (`wren_o`, `wraddr_o`, `wrdata_o`, `rden_o`, `rdaddr_o`, `rddata_i`).

# Behaviour
Extracted from `cc_ram_fifo`. Setting `g_ENABLE_CDC = 0` bypasses gray-code pointer synchronizers and reset synchronizers for single-clock operation.

# Integration
- RTL path: `src/memory/ram_fifo_ctrl.sv`.

# Examples
See `src/memory/cc_ram_fifo.sv` and `src/memory/muxed_ram_fifo.sv`.

# Verification
| Self-checking TB | Path | FV |
| --- | --- | --- |
| indirect | `sim/memory/cc_ram_fifo_tb.sv`, `sim/memory/muxed_ram_fifo_tb.sv` | — |

# Agent notes
- Edit `sysml/parts/memory/ram_fifo_ctrl.sysml` before RTL.

# Related
- [cc_ram_fifo](/modules/memory/cc_ram_fifo.md)
- [muxed_ram_fifo](/modules/memory/muxed_ram_fifo.md)
