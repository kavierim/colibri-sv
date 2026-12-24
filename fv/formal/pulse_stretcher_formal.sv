// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// SymbiYosys formal wrapper for pulse_stretcher (g_LENGTH = 3).

`timescale 1ns/1ps

module pulse_stretcher_formal #(
  parameter int g_LENGTH = 3
) (
  input logic clk_i,
  input logic reset_i,
  input logic pulse_i
);

  logic pulse_o;
  logic past_valid = 1'b0;

  pulse_stretcher #(
    .g_LENGTH(g_LENGTH)
  ) dut (
    .clk_i(clk_i),
    .reset_i(reset_i),
    .pulse_i(pulse_i),
    .pulse_o(pulse_o)
  );

  localparam int c_CNT_W = colibri_utils::downto_width(colibri_utils::log2ceil(g_LENGTH));
  logic [c_CNT_W-1:0] since_pulse = '0;
  logic               armed       = 1'b0;
  logic               past_rst    = 1'b1;
  logic               past_pulse  = 1'b0;

  always_ff @(posedge clk_i) begin
    past_valid <= 1'b1;
    past_rst   <= reset_i;
    past_pulse <= pulse_i;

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

  always_comb begin
    if (!past_valid)
      assume(reset_i);
  end

  always_ff @(posedge clk_i) begin
    if (past_valid) begin
      if (past_rst)
        assert(!pulse_o);
      if (!past_rst && past_pulse)
        assert(pulse_o);
      if (!past_rst && armed)
        assert(pulse_o);
      if (!past_rst && !armed)
        assert(!pulse_o);

      // Reachability covers
      cover(armed && (since_pulse == c_CNT_W'(g_LENGTH - 1)) && pulse_o);
      cover(armed && pulse_i && !reset_i);
      cover(!armed && !pulse_o && !reset_i);
    end
  end

endmodule
