// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Modified: 2026-12-24, Kari Vierimaa, Kempele, Finland.
// Translated from VHDL to SystemVerilog.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

// Self-checking testbench for pulse_stretcher (g_LENGTH = 3).

`timescale 1ns/1ps

module pulse_stretcher_tb;

  localparam int g_LENGTH = 3;

  logic clk = 1'b1;
  logic reset = 1'b1;
  logic pulse_in = 1'b0;
  logic pulse_out;
  int   since_pulse = g_LENGTH;
  bit   check_en = 1'b0;
  int   cov_full = 0, cov_retrig = 0, cov_reset = 0;

  always #2.5 clk = ~clk;

  pulse_stretcher #(
    .g_LENGTH(g_LENGTH)
  ) dut (
    .clk_i(clk),
    .reset_i(reset),
    .pulse_i(pulse_in),
    .pulse_o(pulse_out)
  );

  always_ff @(posedge clk) begin : proc_model
    if (reset)
      since_pulse <= g_LENGTH;
    else if (pulse_in)
      since_pulse <= 0;
    else if (since_pulse != g_LENGTH)
      since_pulse <= since_pulse + 1;
  end

  always @(posedge clk) begin : proc_check
    if (check_en) begin
      if (since_pulse != g_LENGTH) begin
        if (!pulse_out)
          $fatal(1, "pulse_stretcher_tb: expected high, since_pulse=%0d", since_pulse);
      end else begin
        if (pulse_out)
          $fatal(1, "pulse_stretcher_tb: expected low when idle");
      end
      if ((since_pulse == (g_LENGTH - 1)) && !pulse_in && !reset) cov_full++;
      if (pulse_out && pulse_in && !reset) cov_retrig++;
      if (pulse_out && reset) cov_reset++;
    end
  end

  initial begin
    int kind;
    int high_cnt;
    repeat (2) @(posedge clk);
    @(negedge clk);
    reset    = 1'b0;
    check_en = 1'b1;

    while ((cov_full < 20) || (cov_retrig < 20) || (cov_reset < 10)) begin
      kind = $urandom_range(0, 9);
      @(negedge clk);
      if (kind == 0) begin
        reset = 1'b1;
      end else if (kind <= 4) begin
        pulse_in = 1'b1;
      end else if (kind == 5) begin
        pulse_in = 1'b1;
        repeat ($urandom_range(1, 2 * g_LENGTH)) @(posedge clk);
      end
      @(posedge clk);
      @(negedge clk);
      reset    = 1'b0;
      pulse_in = 1'b0;
      repeat ($urandom_range(0, 2 * g_LENGTH)) @(posedge clk);
    end

    // Periodic strobe of period 2*g_LENGTH must produce 50% duty cycle.
    repeat (2 * g_LENGTH) @(posedge clk);
    for (int i = 0; i < 10; i++) begin
      @(negedge clk);
      pulse_in = 1'b1;
      @(posedge clk);
      @(negedge clk);
      pulse_in = 1'b0;
      repeat (2 * g_LENGTH - 1) @(posedge clk);
    end

    high_cnt = 0;
    for (int i = 1; i <= 2 * g_LENGTH; i++) begin
      @(negedge clk);
      pulse_in = ((i % (2 * g_LENGTH)) == 1);
      @(posedge clk);
      #1;
      if (pulse_out) high_cnt++;
    end
    @(negedge clk);
    pulse_in = 1'b0;
    if (high_cnt != g_LENGTH)
      $fatal(1, "pulse_stretcher_tb: duty cycle got %0d exp %0d", high_cnt, g_LENGTH);

    $display("PASS pulse_stretcher_tb");
    $finish;
  end

endmodule
