---
type: Module
title: packet_demux
description: Avalon-ST packet dispatcher / demultiplexer with drop support.
tags: [domain:packet, module:packet_demux]
status: draft
resource: src/packet/packet_demux.sv
model: sysml://Colibri::Packet::packet_demux
provenance:
  upstream_path: gitlab.com/colibri-cern/colibri
  pinned_commit: 9bbe453
---
# Purpose
Dispatches an Avalon-ST packet stream to one of `g_NUM_OUTPUTS` outputs based on a sideband header sampled at SOP, or drops it when `sel_i == g_NUM_OUTPUTS`.

# When to use
Use to route incoming packets to multiple downstream ports using custom header selection logic.

# Schema
Parameters: `g_NUM_OUTPUTS`, `g_DATA_WIDTH`, `g_HEADER_WIDTH`, `g_REGISTER_DATAPATH`. Ports: `clk_i`, `reset_i`, Avalon-ST sink + `snk_header_i`, `pipe_hdr_o`, `sel_i`, Avalon-ST source vectors (packed `src_data_o`/`src_empty_o`).

# Behaviour
In SystemVerilog, the VHDL-2008 generic function `g_select_function` is replaced by exposing `pipe_hdr_o` and accepting `sel_i` (`0..g_NUM_OUTPUTS`). Uses `stream_buffer` with a flat vector to avoid Verilator 5.020 struct-parameter issues.

# Integration
- RTL path: `src/packet/packet_demux.sv`.

# Examples
See `sim/packet/packet_demux_tb.sv`.

# Verification
| Self-checking TB | Path | FV |
| --- | --- | --- |
| yes | `sim/packet/packet_demux_tb.sv` | — |

# Agent notes
- Edit `sysml/parts/packet/packet_demux.sysml` before RTL.

# Related
- [deinterleaver](/modules/packet/deinterleaver.md)
