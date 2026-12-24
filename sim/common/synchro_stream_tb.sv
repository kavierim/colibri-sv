// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Modified: 2026-12-24, Kari Vierimaa, Kempele, Finland.
// Translated from VHDL to SystemVerilog.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

// Self-checking testbench for synchro_stream (17 ns -> 10 ns, >= 1 idle cycle).

`timescale 1ns/1ps

module synchro_stream_tb;

  localparam int c_TEST_SIZE  = 256;
  localparam int c_DATA_WIDTH = 4;
  localparam int c_NUM_STAGES = 2;

  logic snk_clk = 1'b1;
  logic src_clk = 1'b1;
  logic reset = 1'b1;
  logic [c_DATA_WIDTH-1:0] snk_data = '0;
  logic snk_valid = 1'b0;
  logic [c_DATA_WIDTH-1:0] src_data;
  logic src_valid;

  always #8.5 snk_clk = ~snk_clk;
  always #5.0 src_clk = ~src_clk;

  synchro_stream #(
    .g_DATA_WIDTH(c_DATA_WIDTH),
    .g_NUM_STAGES(c_NUM_STAGES)
  ) dut (
    .snk_clk_i(snk_clk),
    .src_clk_i(src_clk),
    .reset_i(reset),
    .snk_data_i(snk_data),
    .snk_valid_i(snk_valid),
    .src_data_o(src_data),
    .src_valid_o(src_valid)
  );

  logic [c_DATA_WIDTH-1:0] exp_q [$];
  int rx_cnt = 0;

  always @(posedge src_clk) begin
    if (!reset && src_valid) begin
      logic [c_DATA_WIDTH-1:0] exp;
      if (exp_q.size() == 0)
        $fatal(1, "synchro_stream_tb: unexpected output %h", src_data);
      exp = exp_q.pop_front();
      if (src_data !== exp)
        $fatal(1, "synchro_stream_tb: beat %0d got %h exp %h", rx_cnt, src_data, exp);
      rx_cnt++;
    end
  end

  initial begin
    #17;
    reset = 1'b0;
    repeat (6) @(posedge snk_clk);

    for (int i = 0; i < c_TEST_SIZE; i++) begin
      logic [c_DATA_WIDTH-1:0] val;
      val = c_DATA_WIDTH'($urandom);
      @(negedge snk_clk);
      snk_data  = val;
      snk_valid = 1'b1;
      exp_q.push_back(val);
      @(posedge snk_clk);
      // At least 1 idle cycle between valid beats (rate <= 1/((stages+1)*T_src)).
      @(negedge snk_clk);
      snk_valid = 1'b0;
      @(posedge snk_clk);
    end

    wait (rx_cnt == c_TEST_SIZE);
    repeat (5) @(posedge src_clk);
    if (exp_q.size() != 0)
      $fatal(1, "synchro_stream_tb: leftover %0d", exp_q.size());
    $display("PASS synchro_stream_tb");
    $finish;
  end

  initial begin
    #100us;
    $fatal(1, "synchro_stream_tb: timeout rx=%0d/%0d", rx_cnt, c_TEST_SIZE);
  end

endmodule
