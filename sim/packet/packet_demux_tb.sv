// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Modified: 2026-12-24, Kari Vierimaa, Kempele, Finland.
// Translated from VHDL to SystemVerilog.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

// Self-checking testbench for packet_demux (routes to 0..2, drops on 3).

`timescale 1ns/1ps

module packet_demux_tb;

  localparam int c_NUM_OUT  = 3;
  localparam int c_DATA_W   = 32;
  localparam int c_HDR_W    = 8;
  localparam int c_EMPTY_W  = colibri_types::avst_empty_width(c_DATA_W, 8);
  localparam int c_SEL_W    = colibri_utils::downto_width(colibri_utils::log2ceil(c_NUM_OUT + 1));

  logic clk = 1'b0;
  logic reset = 1'b1;
  logic snk_sop = 1'b0, snk_eop = 1'b0, snk_valid = 1'b0;
  logic snk_ready;
  logic [c_DATA_W-1:0] snk_data = '0;
  logic [c_EMPTY_W-1:0] snk_empty = '0;
  logic [c_HDR_W-1:0] snk_hdr = '0;
  logic [c_HDR_W-1:0] pipe_hdr;
  logic [c_SEL_W-1:0] sel;
  logic [c_NUM_OUT-1:0] src_sop, src_eop, src_valid;
  logic [c_NUM_OUT-1:0] src_ready = '1;
  logic [c_NUM_OUT*c_DATA_W-1:0] src_data;
  logic [c_NUM_OUT*c_EMPTY_W-1:0] src_empty;

  always #5 clk = ~clk;

  // Simple selector matching g_select_function: pass 0..c_NUM_OUT-1, else drop (c_NUM_OUT).
  assign sel = (pipe_hdr < c_HDR_W'(c_NUM_OUT)) ? pipe_hdr[c_SEL_W-1:0] : c_SEL_W'(c_NUM_OUT);

  packet_demux #(
    .g_NUM_OUTPUTS(c_NUM_OUT),
    .g_DATA_WIDTH(c_DATA_W),
    .g_HEADER_WIDTH(c_HDR_W),
    .g_REGISTER_DATAPATH(1'b0)
  ) dut (
    .clk_i(clk),
    .reset_i(reset),
    .snk_sop_i(snk_sop),
    .snk_eop_i(snk_eop),
    .snk_valid_i(snk_valid),
    .snk_ready_o(snk_ready),
    .snk_data_i(snk_data),
    .snk_empty_i(snk_empty),
    .snk_header_i(snk_hdr),
    .pipe_hdr_o(pipe_hdr),
    .sel_i(sel),
    .src_sop_o(src_sop),
    .src_eop_o(src_eop),
    .src_valid_o(src_valid),
    .src_ready_i(src_ready),
    .src_data_o(src_data),
    .src_empty_o(src_empty)
  );

  // Fixed memories (Verilator 5.020 miscompiles arrays of queues).
  logic [c_DATA_W-1:0] exp_mem [0:c_NUM_OUT-1][0:63];
  int exp_wr [0:c_NUM_OUT-1];
  int exp_rd [0:c_NUM_OUT-1];
  int rx_pkts [0:c_NUM_OUT-1];

  always @(posedge clk) begin
    if (!reset) begin
      for (int ch = 0; ch < c_NUM_OUT; ch++) begin
        if (src_valid[ch] && src_ready[ch]) begin
          logic [c_DATA_W-1:0] exp;
          if (exp_rd[ch] == exp_wr[ch])
            $fatal(1, "packet_demux_tb ch=%0d unexpected beat %h", ch, src_data[ch*c_DATA_W +: c_DATA_W]);
          exp = exp_mem[ch][exp_rd[ch]];
          exp_rd[ch]++;
          if (src_data[ch*c_DATA_W +: c_DATA_W] !== exp)
            $fatal(1, "packet_demux_tb ch=%0d got=%h exp=%h", ch, src_data[ch*c_DATA_W +: c_DATA_W], exp);
          if (src_eop[ch])
            rx_pkts[ch]++;
        end
      end
    end
  end

  task automatic send_pkt(input logic [c_HDR_W-1:0] hdr, input int n_beats, input logic [c_DATA_W-1:0] base);
    for (int b = 0; b < n_beats; b++) begin
      @(negedge clk);
      snk_valid = 1'b1;
      snk_sop   = (b == 0);
      snk_eop   = (b == (n_beats - 1));
      snk_hdr   = hdr;
      snk_data  = base + c_DATA_W'(b);
      snk_empty = '0;
      if (int'(hdr) < c_NUM_OUT) begin
        exp_mem[int'(hdr)][exp_wr[int'(hdr)]] = snk_data;
        exp_wr[int'(hdr)]++;
      end
      do @(posedge clk); while (!snk_ready);
    end
    @(negedge clk);
    snk_valid = 1'b0;
  endtask

  initial begin
    for (int ch = 0; ch < c_NUM_OUT; ch++) begin
      rx_pkts[ch] = 0;
      exp_wr[ch]  = 0;
      exp_rd[ch]  = 0;
    end
    repeat (3) @(posedge clk);
    @(negedge clk);
    reset = 1'b0;

    // Route packets to outputs 0, 1, 2, and drop one with hdr = 8'hFF.
    send_pkt(8'h00, 3, 32'hA000_0000);
    send_pkt(8'hFF, 2, 32'hDEAD_0000);
    send_pkt(8'h01, 4, 32'hB000_0000);
    send_pkt(8'h02, 1, 32'hC000_0000);
    send_pkt(8'h00, 2, 32'hD000_0000);

    repeat (10) @(posedge clk);

    if ((rx_pkts[0] != 2) || (rx_pkts[1] != 1) || (rx_pkts[2] != 1))
      $fatal(1, "packet_demux_tb: pkt counts %0d %0d %0d", rx_pkts[0], rx_pkts[1], rx_pkts[2]);
    for (int ch = 0; ch < c_NUM_OUT; ch++) begin
      if (exp_rd[ch] != exp_wr[ch])
        $fatal(1, "packet_demux_tb: ch=%0d leftover %0d", ch, exp_wr[ch] - exp_rd[ch]);
    end
    $display("PASS packet_demux_tb");
    $finish;
  end

  initial begin
    #20us;
    $fatal(1, "packet_demux_tb: timeout");
  end

endmodule
