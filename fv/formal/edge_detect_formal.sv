// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// SymbiYosys formal wrapper for edge_detect (g_RESET_VAL = 1'b0).

`timescale 1ns/1ps

module edge_detect_formal #(
  parameter logic g_RESET_VAL = 1'b0
) (
  input logic clk_i,
  input logic data_i
);

  logic pulse_o;
  logic past_valid = 1'b0;
  logic past_data  = g_RESET_VAL;

  edge_detect #(
    .g_RESET_VAL(g_RESET_VAL)
  ) dut (
    .clk_i(clk_i),
    .data_i(data_i),
    .pulse_o(pulse_o)
  );

  always_ff @(posedge clk_i) begin
    past_valid <= 1'b1;
    past_data  <= data_i;
  end

  always_comb begin
    if (!past_valid)
      assume(data_i == g_RESET_VAL);
  end

  always_ff @(posedge clk_i) begin
    if (past_valid) begin
      // Rising transition from g_RESET_VAL emits a pulse.
      if ((past_data == g_RESET_VAL) && (data_i != g_RESET_VAL))
        assert(pulse_o != g_RESET_VAL);
      // Falling transition back to g_RESET_VAL does not emit a pulse.
      if ((past_data != g_RESET_VAL) && (data_i == g_RESET_VAL))
        assert(pulse_o == g_RESET_VAL);
      // Stable input does not emit a pulse.
      if (data_i == past_data)
        assert(pulse_o == g_RESET_VAL);

      cover((past_data == g_RESET_VAL) && (data_i != g_RESET_VAL) && (pulse_o != g_RESET_VAL));
      cover((past_data != g_RESET_VAL) && (data_i == g_RESET_VAL) && (pulse_o == g_RESET_VAL));
    end
  end

endmodule
