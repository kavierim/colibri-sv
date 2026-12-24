---
type: Module
title: aurora_opt_rx
description: Optimized multi-lane Aurora 64b/66b receiver using synchro_stream and muxed_ram_fifo.
tags: [domain:proto, module:aurora_opt_rx]
status: draft
resource: src/proto/aurora_64b66b/optimized/aurora_opt_rx.sv
model: sysml://Colibri::Proto::Aurora_64b66b::Optimized::aurora_opt_rx
provenance:
  upstream_path: gitlab.com/colibri-cern/colibri
  pinned_commit: 9bbe453
---
# Purpose
Area-optimized variant of `aurora_rx` defaulting to `g_ELASTIC_FIFO = 0` (`synchro_stream`) and using `channel_bond_opt` (`muxed_ram_fifo`).

# When to use
Use for multi-lane Aurora RX links where a faster `ram_clk_i = src_clk_i * g_N_LANES` is available and memory footprint matters.

# Schema
Parameters: `g_N_LANES`, `g_LANE_WIDTH`, `g_GBX_BUF_SIZE`, `g_DISABLE_DESCRAMBLER`, `g_SH_INVALID_CNT_MAX`, `g_ELASTIC_FIFO`. Ports: `aurora_rx` ports plus `ram_clk_i`.

# Behaviour
Matches `aurora_rx` pipeline (`cc_gearbox_up` -> `descrambler`/`meta_buffer` -> `block_sync_fsm` -> `channel_bond_opt` -> `aurora_st_decoder`).

# Integration
- RTL path: `src/proto/aurora_64b66b/optimized/aurora_opt_rx.sv`.

# Verification
| Self-checking TB | Path | FV |
| --- | --- | --- |
| no | — | — |

# Agent notes
- Edit `sysml/parts/proto/aurora_64b66b/optimized/aurora_opt_rx.sysml` before RTL.

# Related
- [aurora_rx](/modules/proto/aurora_64b66b/aurora_rx.md)
- [channel_bond_opt](/modules/proto/aurora_64b66b/channel_bond_opt.md)
