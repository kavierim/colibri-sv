---
type: Module
title: channel_bond_opt
description: Optimized multi-lane Aurora channel bonding using a shared muxed_ram_fifo.
tags: [domain:proto, module:channel_bond_opt]
status: draft
resource: src/proto/aurora_64b66b/optimized/channel_bond_opt.sv
model: sysml://Colibri::Proto::Aurora_64b66b::Optimized::channel_bond_opt
provenance:
  upstream_path: gitlab.com/colibri-cern/colibri
  pinned_commit: 9bbe453
---
# Purpose
Aligns skew across multiple Aurora 64b/66b lanes using one shared `muxed_ram_fifo` instead of per-lane FIFOs.

# When to use
Used by `aurora_opt_rx` when `g_N_LANES > 1` and `clk_ram_i = g_N_LANES * clk_i` is available.

# Schema
Parameters: `g_N_LANES`, `g_BUF_SIZE`, `g_REGISTER_OUT`. Ports: `channel_bond` ports plus `clk_ram_i`.

# Behaviour
Same bonding FSM as `channel_bond`, backed by `muxed_ram_fifo`.

# Integration
- RTL path: `src/proto/aurora_64b66b/optimized/channel_bond_opt.sv`.

# Verification
| Self-checking TB | Path | FV |
| --- | --- | --- |
| no | — | — |

# Agent notes
- Edit `sysml/parts/proto/aurora_64b66b/optimized/channel_bond_opt.sysml` before RTL.

# Related
- [channel_bond](/modules/proto/aurora_64b66b/channel_bond.md)
- [muxed_ram_fifo](/modules/memory/muxed_ram_fifo.md)
