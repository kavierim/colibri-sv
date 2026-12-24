// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Modified: 2026-12-24, Kari Vierimaa, Kempele, Finland.
// Translated from VHDL to SystemVerilog.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

// Self-checking testbench for muxed_ram_fifo (8 channels, FWFT mode).

`timescale 1ns/1ps

module muxed_ram_fifo_tb;

  localparam int c_TEST_SIZE    = 8;
  localparam int c_NUM_WORDS    = 8;
  localparam int c_DATA_WIDTH   = 8;
  localparam int c_NUM_CHANNELS = 8;
  localparam bit c_ENABLE_FWFT  = 1'b1;
  localparam int c_USEDW_W      = colibri_utils::downto_width(colibri_utils::log2ceil(c_NUM_WORDS));

  logic clk = 1'b1;
  logic clk_ram = 1'b1;
  logic reset = 1'b1;
  logic [c_NUM_CHANNELS*c_DATA_WIDTH-1:0] data_p = '0;
  logic [c_NUM_CHANNELS-1:0] wrreq = '0;
  logic [c_NUM_CHANNELS-1:0] rdreq = '0;
  logic [c_NUM_CHANNELS*c_DATA_WIDTH-1:0] q_p;
  logic [c_NUM_CHANNELS*c_USEDW_W-1:0] usedw_p;
  logic [c_NUM_CHANNELS-1:0] empty;
  logic [c_NUM_CHANNELS-1:0] full;

  always #8 clk = ~clk;
  always #1 clk_ram = ~clk_ram;

  // verilator lint_off UNUSEDSIGNAL
  wire _unused_usedw = ^usedw_p;
  // verilator lint_on UNUSEDSIGNAL

  muxed_ram_fifo #(
    .g_NUM_WORDS(c_NUM_WORDS),
    .g_DATA_WIDTH(c_DATA_WIDTH),
    .g_NUM_CHANNELS(c_NUM_CHANNELS),
    .g_ENABLE_FWFT(c_ENABLE_FWFT)
  ) dut (
    .clk_i(clk),
    .clk_ram_i(clk_ram),
    .reset_i(reset),
    .data_i(data_p),
    .wrreq_i(wrreq),
    .rdreq_i(rdreq),
    .q_o(q_p),
    .usedw_o(usedw_p),
    .empty_o(empty),
    .full_o(full)
  );

  logic [c_DATA_WIDTH-1:0] exp_mem [0:c_NUM_CHANNELS-1][0:c_TEST_SIZE-1];
  int tx_idx [0:c_NUM_CHANNELS-1];
  int rx_idx [0:c_NUM_CHANNELS-1];
  logic [c_NUM_CHANNELS-1:0] done;

  initial begin
    for (int ch = 0; ch < c_NUM_CHANNELS; ch++) begin
      tx_idx[ch] = 0;
      rx_idx[ch] = 0;
      done[ch]   = 1'b0;
      for (int i = 0; i < c_TEST_SIZE; i++)
        exp_mem[ch][i] = c_DATA_WIDTH'((ch * 32) + i + 1);
    end

    repeat (4) @(posedge clk);
    reset = 1'b0;

    // Drive synchronously right after posedge clk (10 ps delta) so clk_ram
    // samples stable inputs throughout the whole slow clock period.
    while (!(&done)) begin
      @(posedge clk);
      for (int ch = 0; ch < c_NUM_CHANNELS; ch++) begin
        if (wrreq[ch] && !full[ch])
          tx_idx[ch]++;
        if (rdreq[ch] && !empty[ch]) begin
          logic [c_DATA_WIDTH-1:0] gotb;
          gotb = q_p[ch*c_DATA_WIDTH +: c_DATA_WIDTH];
          if (gotb !== exp_mem[ch][rx_idx[ch]])
            $fatal(1, "muxed_ram_fifo_tb ch=%0d idx=%0d got=%h exp=%h",
                   ch, rx_idx[ch], gotb, exp_mem[ch][rx_idx[ch]]);
          rx_idx[ch]++;
          if (rx_idx[ch] == c_TEST_SIZE)
            done[ch] = 1'b1;
        end
      end
      #10ps;
      for (int ch = 0; ch < c_NUM_CHANNELS; ch++) begin
        if ((tx_idx[ch] < c_TEST_SIZE) && !full[ch] && ($urandom_range(0, 1) == 1)) begin
          wrreq[ch] = 1'b1;
          data_p[ch*c_DATA_WIDTH +: c_DATA_WIDTH] = exp_mem[ch][tx_idx[ch]];
        end else begin
          wrreq[ch] = 1'b0;
        end
        if ((rx_idx[ch] < c_TEST_SIZE) && !empty[ch] && ($urandom_range(0, 1) == 1))
          rdreq[ch] = 1'b1;
        else
          rdreq[ch] = 1'b0;
      end
    end

    $display("PASS muxed_ram_fifo_tb");
    $finish;
  end

  initial begin
    #20us;
    $fatal(1, "muxed_ram_fifo_tb: timeout done=%b", done);
  end

endmodule
