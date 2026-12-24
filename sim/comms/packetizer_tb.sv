// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Modified: 2026-12-24, Kari Vierimaa, Kempele, Finland.
// Translated from VHDL to SystemVerilog.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

// Self-checking testbench for packetizer (8->32 and 8->8, incl. size=0,
// normal packet, partial last beat with empty, and too-small error packet).

`timescale 1ns/1ps

module packetizer_case #(
  parameter int g_INPUT_WIDTH      = 8,
  parameter int g_OUTPUT_WIDTH     = 32,
  parameter int g_MAX_PACKET_BYTES = 16
) (
  output logic done
);

  localparam int c_SIZE_W  = colibri_utils::log2ceil(g_MAX_PACKET_BYTES) + 1;
  localparam int c_EMPTY_W = colibri_types::avst_empty_width(g_OUTPUT_WIDTH, 8);
  localparam int c_RATIO   = g_OUTPUT_WIDTH / g_INPUT_WIDTH;
  localparam int c_FBYTES  = g_OUTPUT_WIDTH / 8;

  logic                      clk = 1'b0;
  logic                      reset = 1'b1;
  logic [c_SIZE_W-1:0]       pkt_size = '0;
  logic [g_INPUT_WIDTH-1:0]  snk_data = '0;
  logic                      snk_valid = 1'b0;
  logic                      snk_hdr_match;
  logic                      src_sop, src_eop, src_valid, src_error;
  logic [g_OUTPUT_WIDTH-1:0] src_data;
  logic [c_EMPTY_W-1:0]      src_empty;

  always #5 clk = ~clk;

  assign snk_hdr_match = (snk_data == g_INPUT_WIDTH'(8'hAA));

  packetizer #(
    .g_INPUT_WIDTH(g_INPUT_WIDTH),
    .g_OUTPUT_WIDTH(g_OUTPUT_WIDTH),
    .g_MAX_PACKET_BYTES(g_MAX_PACKET_BYTES)
  ) dut (
    .clk_i(clk),
    .reset_i(reset),
    .pkt_size_i(pkt_size),
    .snk_data_i(snk_data),
    .snk_valid_i(snk_valid),
    .snk_header_match_i(snk_hdr_match),
    .src_sop_o(src_sop),
    .src_eop_o(src_eop),
    .src_valid_o(src_valid),
    .src_error_o(src_error),
    .src_data_o(src_data),
    .src_empty_o(src_empty)
  );

  int got_beats = 0;
  logic [g_OUTPUT_WIDTH-1:0] exp_data [$];
  logic exp_sop [$], exp_eop [$], exp_err [$];
  logic [c_EMPTY_W-1:0] exp_empty [$];

  always @(posedge clk) begin
    if (!reset && src_valid) begin
      if (exp_data.size() == 0)
        $fatal(1, "packetizer_tb (%0d->%0d): unexpected beat %h", g_INPUT_WIDTH, g_OUTPUT_WIDTH, src_data);
      if (src_sop !== exp_sop.pop_front())
        $fatal(1, "packetizer_tb (%0d->%0d): sop mismatch beat %0d", g_INPUT_WIDTH, g_OUTPUT_WIDTH, got_beats);
      if (src_eop !== exp_eop.pop_front())
        $fatal(1, "packetizer_tb (%0d->%0d): eop mismatch beat %0d", g_INPUT_WIDTH, g_OUTPUT_WIDTH, got_beats);
      if (src_error !== exp_err.pop_front())
        $fatal(1, "packetizer_tb (%0d->%0d): err mismatch beat %0d", g_INPUT_WIDTH, g_OUTPUT_WIDTH, got_beats);
      if (src_empty !== exp_empty.pop_front())
        $fatal(1, "packetizer_tb (%0d->%0d): empty mismatch beat %0d got=%0d", g_INPUT_WIDTH, g_OUTPUT_WIDTH, got_beats, src_empty);
      if (src_data !== exp_data.pop_front())
        $fatal(1, "packetizer_tb (%0d->%0d): data mismatch beat %0d got=%h", g_INPUT_WIDTH, g_OUTPUT_WIDTH, got_beats, src_data);
      got_beats++;
    end
  end

  task automatic send_beat(input logic [g_INPUT_WIDTH-1:0] d, input int sz);
    @(negedge clk);
    snk_data  = d;
    snk_valid = 1'b1;
    pkt_size  = c_SIZE_W'(sz);
    @(posedge clk);
  endtask

  task automatic send_pkt(input int pkt_sz, input logic [7:0] base_val);
    int n_frames;
    int eff_sz;
    eff_sz   = (pkt_sz == 0) ? g_MAX_PACKET_BYTES : pkt_sz;
    n_frames = (eff_sz + c_FBYTES - 1) / c_FBYTES;

    if ((pkt_sz != 0) && (pkt_sz <= c_FBYTES)) begin
      logic [g_OUTPUT_WIDTH-1:0] w = '0;
      w[(c_RATIO - 1)*g_INPUT_WIDTH +: g_INPUT_WIDTH] = 8'hAA;
      exp_data.push_back(w);
      exp_sop.push_back(1'b1);
      exp_eop.push_back(1'b1);
      exp_err.push_back(1'b1);
      exp_empty.push_back('0);
      send_beat(8'hAA, pkt_sz);
      return;
    end

    for (int f = 0; f < n_frames; f++) begin
      logic [g_OUTPUT_WIDTH-1:0] w = '0;
      for (int k = 0; k < c_RATIO; k++) begin
        logic [7:0] b;
        b = ((f == 0) && (k == 0)) ? 8'hAA : (base_val + 8'(f * c_RATIO + k));
        w[(c_RATIO - 1 - k)*g_INPUT_WIDTH +: g_INPUT_WIDTH] = b;
        send_beat(b, pkt_sz);
      end
      exp_data.push_back(w);
      exp_sop.push_back(f == 0);
      exp_eop.push_back(f == (n_frames - 1));
      exp_err.push_back(1'b0);
      exp_empty.push_back((f == (n_frames - 1)) ? c_EMPTY_W'(n_frames * c_FBYTES - eff_sz) : '0);
    end
  endtask

  initial begin
    done = 1'b0;
    repeat (3) @(posedge clk);
    @(negedge clk);
    reset = 1'b0;

    // Noise before header must be ignored.
    send_beat(8'h55, 8);
    send_beat(8'h12, 8);
    // Normal partial-last-beat packet (7 bytes).
    send_pkt(7, 8'h10);
    // Too-small error packet.
    send_pkt(c_FBYTES, 8'h20);
    // size=0 -> g_MAX_PACKET_BYTES.
    send_pkt(0, 8'h30);

    @(negedge clk);
    snk_valid = 1'b0;
    repeat (4) @(posedge clk);

    if (exp_data.size() != 0)
      $fatal(1, "packetizer_tb (%0d->%0d): missing %0d beats", g_INPUT_WIDTH, g_OUTPUT_WIDTH, exp_data.size());
    done = 1'b1;
  end

endmodule

module packetizer_tb;
  logic d0, d1;
  packetizer_case #(.g_INPUT_WIDTH(8), .g_OUTPUT_WIDTH(8),  .g_MAX_PACKET_BYTES(16)) u0 (.done(d0));
  packetizer_case #(.g_INPUT_WIDTH(8), .g_OUTPUT_WIDTH(32), .g_MAX_PACKET_BYTES(16)) u1 (.done(d1));

  initial begin
    wait (d0 && d1);
    $display("PASS packetizer_tb");
    $finish;
  end
  initial begin
    #20us;
    $fatal(1, "packetizer_tb: timeout");
  end
endmodule
