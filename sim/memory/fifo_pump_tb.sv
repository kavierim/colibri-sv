// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Modified: 2026-12-24, Kari Vierimaa, Kempele, Finland.
// Translated from VHDL to SystemVerilog.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

// Self-checking testbench for fifo_pump (ratio=3, standard and FWFT modes).

`timescale 1ns/1ps

module fifo_pump_case #(
  parameter int g_CLOCK_PUMP_RATIO = 3,
  parameter bit g_ENABLE_FWFT      = 1'b0
) (
  output logic done
);

  localparam int c_NUM_WORDS  = 4;
  localparam int c_DATA_WIDTH = 16;
  localparam int  c_RAM_WIDTH  = colibri_utils::div_ceil(c_DATA_WIDTH, g_CLOCK_PUMP_RATIO);
  localparam int  c_CLK_HALF   = 75;
  localparam int  c_RAM_HALF   = 25;

  logic reset = 1'b1;
  logic clk = 1'b1;
  logic clk_ram = 1'b1;
  logic [c_DATA_WIDTH-1:0] data = '0;
  logic wrreq = 1'b0;
  logic rdreq = 1'b0;
  logic [c_DATA_WIDTH-1:0] q;
  logic empty;
  logic full;
  logic rd_safe;
  logic rrd_safe;

  logic [c_DATA_WIDTH-1:0] sb [$];
  int n_wr, n_rd;
  int bin3, bin4, bin5, bin6, bin7;

  always #c_CLK_HALF clk = ~clk;
  always #c_RAM_HALF clk_ram = ~clk_ram;

  fifo_pump #(
    .g_NUM_WORDS(c_NUM_WORDS),
    .g_DATA_WIDTH(c_DATA_WIDTH),
    .g_RAM_WIDTH(c_RAM_WIDTH),
    .g_ENABLE_FWFT(g_ENABLE_FWFT)
  ) dut (
    .reset_i(reset),
    .clk_i(clk),
    .clk_ram_i(clk_ram),
    .data_i(data),
    .wrreq_i(wrreq),
    .rdreq_i(rdreq),
    .q_o(q),
    .usedw_o(),
    .empty_o(empty),
    .full_o(full)
  );

  assign rd_safe = rdreq & ~empty;

  always_ff @(posedge clk) begin
    if (reset)
      rrd_safe <= 1'b0;
    else
      rrd_safe <= rd_safe;
  end

  // Check q 1 ns after posedge clk (matching upstream VHDL WaitForClock + 1 ns).
  always @(posedge clk) begin
    #1ns;
    if (!reset && ((g_ENABLE_FWFT && rd_safe) || (!g_ENABLE_FWFT && rrd_safe))) begin
      logic [c_DATA_WIDTH-1:0] exp;
      if (sb.size() == 0)
        $fatal(1, "fifo_pump_tb fwft=%0d: scoreboard empty on read", g_ENABLE_FWFT);
      exp = sb.pop_front();
      if (q !== exp)
        $fatal(1, "fifo_pump_tb fwft=%0d: mismatch got %h exp %h", g_ENABLE_FWFT, q, exp);
      n_rd++;
    end
  end

  always @(posedge clk) begin
    if (!reset) begin
      if (rdreq && wrreq && !empty && !full) bin3++;
      if (rdreq && !wrreq && !empty) bin4++;
      if (!rdreq && wrreq && !full) bin5++;
      if (wrreq && full) bin6++;
      if (rdreq && empty) bin7++;
    end
  end

  // Drive writes on slow clock, mirroring upstream push-when-not-full.
  initial begin
    int iter;
    done = 1'b0;
    n_wr = 0;
    n_rd = 0;
    bin3 = 0;
    bin4 = 0;
    bin5 = 0;
    bin6 = 0;
    bin7 = 0;
    #200ns;
    @(posedge clk);
    #10ps;
    reset = 1'b0;
    repeat (2) @(posedge clk);

    // Drive synchronously right after posedge clk (matching upstream VHDL timing).
    iter = 0;
    while (!((n_wr >= 20) && (bin3 > 0) && (bin4 > 0) && (bin5 > 0) && (bin6 > 0) && (bin7 > 0))) begin
      #10ps;
      if (iter < 20) begin
        wrreq = 1'b1;
        data  = c_DATA_WIDTH'($urandom);
        rdreq = ($urandom_range(0, 1) != 0) && (iter > 12);
      end else begin
        wrreq = ($urandom_range(0, 1) != 0);
        data  = c_DATA_WIDTH'($urandom);
        rdreq = ($urandom_range(0, 1) != 0);
      end
      #1ns;
      if (wrreq && !full) begin
        sb.push_back(data);
        n_wr++;
      end
      @(posedge clk);
      iter++;
      if (iter > 500)
        $fatal(1, "fifo_pump_tb fwft=%0d: cov timeout n_wr=%0d bins=%0d/%0d/%0d/%0d/%0d",
               g_ENABLE_FWFT, n_wr, bin3, bin4, bin5, bin6, bin7);
    end

    // Drain completely.
    #10ps;
    wrreq = 1'b0;
    rdreq = 1'b1;
    iter = 0;
    while (!empty) begin
      @(posedge clk);
      iter++;
      if (iter > 200)
        $fatal(1, "fifo_pump_tb fwft=%0d: drain timeout", g_ENABLE_FWFT);
    end
    @(posedge clk);
    #10ps;
    rdreq = 1'b0;
    @(posedge clk);

    if (sb.size() != 0)
      $fatal(1, "fifo_pump_tb fwft=%0d: leftover %0d", g_ENABLE_FWFT, sb.size());
    done = 1'b1;
  end

endmodule

module fifo_pump_tb;
  logic done_std, done_fwft;

  fifo_pump_case #(.g_CLOCK_PUMP_RATIO(3), .g_ENABLE_FWFT(1'b0)) u_std (.done(done_std));
  fifo_pump_case #(.g_CLOCK_PUMP_RATIO(3), .g_ENABLE_FWFT(1'b1)) u_fwft (.done(done_fwft));

  initial begin
    wait (done_std && done_fwft);
    $display("PASS fifo_pump_tb");
    $finish;
  end

  initial begin
    #200us;
    $fatal(1, "fifo_pump_tb: timeout std=%b fwft=%b", done_std, done_fwft);
  end
endmodule
