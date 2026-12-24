// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// SymbiYosys formal wrapper for synchronous fifo (g_NUM_WORDS = 4, FWFT = 0).

`timescale 1ns/1ps

module fifo_formal #(
  parameter int g_NUM_WORDS = 4,
  parameter int g_WIDTH     = 8
) (
  input logic               clk_i,
  input logic               reset_i,
  input logic [g_WIDTH-1:0] data_i,
  input logic               wrreq_i,
  input logic               rdreq_i
);

  localparam int c_USEDW_W = colibri_utils::log2ceil(g_NUM_WORDS) + 1;

  logic [g_WIDTH-1:0]   q_o;
  logic [c_USEDW_W-1:0] usedw_o;
  logic                 empty_o;
  logic                 full_o;

  fifo #(
    .g_NUM_WORDS(g_NUM_WORDS),
    .g_INPUT_WIDTH(g_WIDTH),
    .g_OUTPUT_WIDTH(g_WIDTH),
    .g_ENABLE_FWFT(1'b0)
  ) dut (
    .clk_i(clk_i),
    .reset_i(reset_i),
    .data_i(data_i),
    .wrreq_i(wrreq_i),
    .rdreq_i(rdreq_i),
    .q_o(q_o),
    .usedw_o(usedw_o),
    .empty_o(empty_o),
    .full_o(full_o)
  );

  logic                 past_valid = 1'b0;
  logic                 past_rst   = 1'b1;
  logic                 past_wr    = 1'b0;
  logic                 past_rd    = 1'b0;
  logic                 past_empty = 1'b1;
  logic                 past_full  = 1'b0;
  logic [c_USEDW_W-1:0] past_usedw = '0;

  always_comb begin
    if (!past_valid)
      assume(reset_i);
    if (reset_i)
      assume(!wrreq_i && !rdreq_i);
  end

  always_ff @(posedge clk_i) begin
    past_valid <= 1'b1;
    past_rst   <= reset_i;
    past_wr    <= wrreq_i;
    past_rd    <= rdreq_i;
    past_empty <= empty_o;
    past_full  <= full_o;
    past_usedw <= usedw_o;

    if (past_valid) begin
      if (past_rst) begin
        assert(empty_o);
        assert(!full_o);
        assert(usedw_o == '0);
      end
      // Inductive invariants: 32-bit integer pointers and occupancy stay bounded.
      assert(dut.wr_ptr >= 0 && dut.wr_ptr < g_NUM_WORDS);
      assert(dut.rd_ptr >= 0 && dut.rd_ptr < g_NUM_WORDS);
      assert(dut.int_usedw >= 0 && dut.int_usedw <= g_NUM_WORDS);
      assert((usedw_o == '0) == empty_o);
      assert((usedw_o == c_USEDW_W'(g_NUM_WORDS)) == full_o);
      assert(usedw_o <= c_USEDW_W'(g_NUM_WORDS));

      if (!past_rst && !reset_i) begin
        if (past_wr && !past_rd && !past_full)
          assert(usedw_o == (past_usedw + c_USEDW_W'(1)));
        if (!past_wr && past_rd && !past_empty)
          assert(usedw_o == (past_usedw - c_USEDW_W'(1)));
        if (past_wr && past_rd && !past_full && !past_empty)
          assert(usedw_o == past_usedw);
        if (past_wr && !past_rd && past_full)
          assert(usedw_o == past_usedw);
        if (!past_wr && past_rd && past_empty)
          assert(usedw_o == past_usedw);
      end

      cover(full_o);
      cover(past_full && !full_o && !reset_i);
      cover(past_valid && !past_rst && !past_empty && empty_o && !reset_i);
    end
  end

endmodule
