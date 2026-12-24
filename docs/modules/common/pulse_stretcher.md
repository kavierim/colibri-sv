---
type: Module
title: pulse_stretcher
description: Retriggerable pulse stretcher.
tags: [domain:common, module:pulse_stretcher]
status: draft
resource: src/common/pulse_stretcher.sv
model: sysml://Colibri::Common::pulse_stretcher
provenance:
  upstream_path: gitlab.com/colibri-cern/colibri
  pinned_commit: 9bbe453
---
# Purpose
Stretches input pulses on `pulse_i` to `g_LENGTH` clock cycles.

# When to use
Use to extend short single- or multi-cycle pulses in the same clock domain.

# Schema
Parameters: `g_LENGTH` (`int`, default `2`). Ports: `clk_i`, `reset_i`, `pulse_i`, `pulse_o`.

# Behaviour
`pulse_o` rises one cycle after `pulse_i` and remains high for `g_LENGTH` cycles after the last cycle where `pulse_i` was high (retriggerable). Synchronous reset clears the counter and output.

# Integration
- RTL path: `src/common/pulse_stretcher.sv`.

# Examples
```systemverilog
pulse_stretcher #(.g_LENGTH(3)) u_pulse_stretcher (
  .clk_i(clk_i), .reset_i(reset_i), .pulse_i(pulse_i), .pulse_o(pulse_o)
);
```

# Verification
| Self-checking TB | Path | FV |
| --- | --- | --- |
| yes | `sim/common/pulse_stretcher_tb.sv` | `fv/common/pulse_stretcher_sva.sv` |

# Agent notes
- Edit `sysml/parts/common/pulse_stretcher.sysml` before RTL.

# Related
- [pulse_stretcher RTL](../../../src/common/pulse_stretcher.sv)
