---
type: Module
title: synchro_stream
description: Clock-domain crossing synchronizer for sparse data streams.
tags: [domain:common, module:synchro_stream]
status: draft
resource: src/common/synchro_stream.sv
model: sysml://Colibri::Common::synchro_stream
provenance:
  upstream_path: gitlab.com/colibri-cern/colibri
  pinned_commit: 9bbe453
---
# Purpose
Low-area CDC alternative to `cc_fifo` for sparse valid streams.

# When to use
Use only when the valid rate does not exceed `1 / ((g_NUM_STAGES + 1) * T_src)`. Otherwise use `cc_fifo`.

# Schema
Parameters: `g_DATA_WIDTH` (`int`, default `8`), `g_NUM_STAGES` (`int`, default `2`). Ports: `snk_clk_i`, `src_clk_i`, `reset_i`, `snk_data_i`, `snk_valid_i`, `src_data_o`, `src_valid_o`.

# Behaviour
Latches `snk_data_i` and toggles a level bit on `snk_valid_i`; synchronizes the level through `g_NUM_STAGES` stages into `src_clk_i` and emits a one-cycle `src_valid_o` pulse on edge detection.

# Integration
- RTL path: `src/common/synchro_stream.sv`.

# Examples
```systemverilog
synchro_stream #(.g_DATA_WIDTH(8), .g_NUM_STAGES(2)) u_synchro_stream (
  .snk_clk_i(snk_clk), .src_clk_i(src_clk), .reset_i(reset),
  .snk_data_i(snk_data), .snk_valid_i(snk_valid),
  .src_data_o(src_data), .src_valid_o(src_valid)
);
```

# Verification
| Self-checking TB | Path | FV |
| --- | --- | --- |
| yes | `sim/common/synchro_stream_tb.sv` | — |

# Agent notes
- Edit `sysml/parts/common/synchro_stream.sysml` before RTL.

# Related
- [synchro_stream RTL](../../../src/common/synchro_stream.sv)
