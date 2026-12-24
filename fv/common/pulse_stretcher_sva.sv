// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Modified: 2026-12-24, Kari Vierimaa, Kempele, Finland.
// Translated from VHDL to SystemVerilog.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

// Translated from fv/common/pulse_stretcher.psl.

`timescale 1ns/1ps

module pulse_stretcher_sva #(
  parameter int g_LENGTH = 2
) (
  input logic clk_i,
  input logic reset_i,
  input logic pulse_i,
  input logic pulse_o
);

  localparam int c_CNT_W = colibri_utils::downto_width(colibri_utils::log2ceil(g_LENGTH));
  logic [c_CNT_W-1:0] since_pulse = c_CNT_W'(g_LENGTH);
  logic               armed = 1'b0;

  always_ff @(posedge clk_i) begin
    if (reset_i) begin
      since_pulse <= '0;
      armed       <= 1'b0;
    end else if (pulse_i) begin
      since_pulse <= '0;
      armed       <= 1'b1;
    end else if (armed && (since_pulse < c_CNT_W'(g_LENGTH - 1))) begin
      since_pulse <= since_pulse + c_CNT_W'(1);
    end else begin
      armed <= 1'b0;
    end
  end

  a_reset_low: assert property (@(posedge clk_i)
    reset_i |=> !pulse_o);

  a_pulse_high: assert property (@(posedge clk_i)
    (!reset_i && pulse_i) |=> pulse_o);

  a_active_high: assert property (@(posedge clk_i)
    (!reset_i && armed) |-> pulse_o);

  a_idle_low: assert property (@(posedge clk_i)
    (!reset_i && !armed) |-> !pulse_o);

endmodule

bind pulse_stretcher pulse_stretcher_sva #(
  .g_LENGTH(g_LENGTH)
) u_pulse_stretcher_sva (
  .clk_i(clk_i),
  .reset_i(reset_i),
  .pulse_i(pulse_i),
  .pulse_o(pulse_o)
);
