// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// SymbiYosys formal wrapper for round-robin arbiter (g_NUM_INPUTS = 4).

`timescale 1ns/1ps

module arbiter_formal #(
  parameter int g_NUM_INPUTS = 4
) (
  input logic                    clk_i,
  input logic                    reset_i,
  input logic [g_NUM_INPUTS-1:0] requests_i
);

  logic [g_NUM_INPUTS-1:0] grants_o;
  logic                    past_valid = 1'b0;
  logic                    prev_idle  = 1'b0;
  logic [g_NUM_INPUTS-1:0] prev_rg    = '0;
  logic [g_NUM_INPUTS-1:0] prev_grant = '0;

  arbiter #(
    .g_NUM_INPUTS(g_NUM_INPUTS)
  ) dut (
    .clk_i(clk_i),
    .reset_i(reset_i),
    .requests_i(requests_i),
    .grants_o(grants_o)
  );

  function automatic logic is_onehot0(input logic [g_NUM_INPUTS-1:0] v);
    return (v & (v - 1'b1)) == '0;
  endfunction

  always_ff @(posedge clk_i) begin
    past_valid <= 1'b1;
    prev_idle  <= !reset_i;
    prev_rg    <= requests_i & grants_o;
    prev_grant <= grants_o;
  end

  always_comb begin
    if (!past_valid)
      assume(reset_i);
    else
      assume(!reset_i);
  end

  always_ff @(posedge clk_i) begin
    if (past_valid && !reset_i) begin
      // Inductive invariant: priority mask is always one-hot, registered grant is one-hot0.
      assert((dut.priority_q != '0) && is_onehot0(dut.priority_q));
      assert(is_onehot0(dut.reg_grants));
      // Mutual exclusion: at most one grant bit is asserted.
      assert(is_onehot0(grants_o));
      // No grant when no request is asserted.
      if (requests_i == '0)
        assert(grants_o == '0);
      // Every asserted grant must correspond to a requester when a new grant is chosen.
      if (prev_idle && ((prev_rg & requests_i) == '0)) begin
        assert((grants_o & ~requests_i) == '0);
        if (requests_i != '0)
          assert((grants_o != '0) && is_onehot0(grants_o));
      end
      // Active grant stays stable while the granted requester stays high.
      if (prev_idle && ((prev_rg & requests_i) != '0))
        assert(grants_o == prev_grant);
      // Handover when the granted requester drops while another requests.
      if (prev_idle && ((prev_rg & requests_i) == '0) && (requests_i != '0))
        assert(grants_o != prev_grant);

      cover(prev_idle && (prev_rg[0]) && (!requests_i[0]) && (grants_o[1]));
      cover(prev_idle && (prev_rg[3]) && (!requests_i[3]) && (grants_o[0]));
    end
  end

endmodule
