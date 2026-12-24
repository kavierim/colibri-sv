---
type: Module
title: packetizer
description: Converts a continuous stream to an Avalon-ST packeted stream.
tags: [domain:comms, module:packetizer]
status: draft
resource: src/comms/packetizer.sv
model: sysml://Colibri::Comms::packetizer
provenance:
  upstream_path: gitlab.com/colibri-cern/colibri
  pinned_commit: 9bbe453
---
# Purpose
Frames a continuous input stream into Avalon-ST packets with optional width upsizing.

# When to use
Use when packet start is identified by an external header detector on `snk_data_i`.

# Schema
Parameters: `g_INPUT_WIDTH`, `g_OUTPUT_WIDTH`, `g_MAX_PACKET_BYTES`. Ports: `clk_i`, `reset_i`, `pkt_size_i`, `snk_data_i`, `snk_valid_i`, `snk_header_match_i`, `src_sop_o`, `src_eop_o`, `src_valid_o`, `src_error_o`, `src_data_o`, `src_empty_o`.

# Behaviour
In SystemVerilog, the VHDL-2008 generic function `g_header_detect_func` is replaced by the `snk_header_match_i` input port evaluated on `snk_data_i`. `pkt_size_i == 0` emits `g_MAX_PACKET_BYTES`; `pkt_size_i <= g_OUTPUT_WIDTH/8` emits a single-beat error packet.

# Integration
- RTL path: `src/comms/packetizer.sv`.

# Examples
```systemverilog
packetizer #(.g_INPUT_WIDTH(8), .g_OUTPUT_WIDTH(32), .g_MAX_PACKET_BYTES(64)) u_packetizer (
  .clk_i(clk), .reset_i(reset), .pkt_size_i(pkt_size),
  .snk_data_i(snk_data), .snk_valid_i(snk_valid),
  .snk_header_match_i(snk_data == 8'hAA),
  .src_sop_o(sop), .src_eop_o(eop), .src_valid_o(valid),
  .src_error_o(err), .src_data_o(data), .src_empty_o(empty)
);
```

# Verification
| Self-checking TB | Path | FV |
| --- | --- | --- |
| yes | `sim/comms/packetizer_tb.sv` | — |

# Agent notes
- Edit `sysml/parts/comms/packetizer.sysml` before RTL.

# Related
- [packetizer RTL](../../../src/comms/packetizer.sv)
