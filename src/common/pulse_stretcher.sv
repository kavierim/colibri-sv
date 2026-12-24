// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Modified: 2026-12-24, Kari Vierimaa, Kempele, Finland.
// Translated from VHDL to SystemVerilog.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

// Retriggerable pulse stretcher.
// pulse_o rises one cycle after pulse_i and stays high for g_LENGTH cycles
// after the last cycle in which pulse_i was high.

`timescale 1ns/1ps

module pulse_stretcher #(
  parameter int g_LENGTH = 2
) (
  input  logic clk_i,
  input  logic reset_i,
  input  logic pulse_i,
  output logic pulse_o
);

  localparam int c_CNT_W = colibri_utils::downto_width(colibri_utils::log2ceil(g_LENGTH));

  if (g_LENGTH < 1) begin : gen_len_check
    $error("ERROR: g_LENGTH must be positive");
  end

  logic [c_CNT_W-1:0] count = '0;
  logic               pulse_reg = 1'b0;

  always_ff @(posedge clk_i) begin : proc_stretch
    if (reset_i) begin
      count     <= '0;
      pulse_reg <= 1'b0;
    end else if (pulse_i) begin
      count     <= c_CNT_W'(g_LENGTH - 1);
      pulse_reg <= 1'b1;
    end else if (count != '0) begin
      count     <= count - c_CNT_W'(1);
      pulse_reg <= 1'b1;
    end else begin
      pulse_reg <= 1'b0;
    end
  end

  assign pulse_o = pulse_reg;

endmodule
