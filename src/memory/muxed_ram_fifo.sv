// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Modified: 2026-12-24, Kari Vierimaa, Kempele, Finland.
// Translated from VHDL to SystemVerilog.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

// Muxed RAM-based FIFO.
// Shares one simple_dpram across g_NUM_CHANNELS using TDM on clk_ram_i
// (integer multiple g_NUM_CHANNELS * clk_i).
// Vector ports are packed to avoid Verilator 5.020 unpacked-array input issues.

`timescale 1ns/1ps

module muxed_ram_fifo #(
  parameter int g_NUM_WORDS    = 8,
  parameter int g_DATA_WIDTH   = 16,
  parameter int g_NUM_CHANNELS = 2,
  parameter bit g_ENABLE_FWFT  = 1'b0,
  parameter colibri_utils::compiler_t g_IMPL_STYLE = colibri_utils::get_compiler(),
  localparam int c_USEDW_W = colibri_utils::downto_width(colibri_utils::log2ceil(g_NUM_WORDS))
) (
  input  logic clk_i,
  input  logic clk_ram_i,
  input  logic reset_i,
  input  logic [g_NUM_CHANNELS*g_DATA_WIDTH-1:0] data_i,
  input  logic [g_NUM_CHANNELS-1:0] wrreq_i,
  input  logic [g_NUM_CHANNELS-1:0] rdreq_i,
  output logic [g_NUM_CHANNELS*g_DATA_WIDTH-1:0] q_o,
  output logic [g_NUM_CHANNELS*c_USEDW_W-1:0] usedw_o,
  output logic [g_NUM_CHANNELS-1:0] empty_o,
  output logic [g_NUM_CHANNELS-1:0] full_o
);

  localparam int c_TOTAL_WORDS = g_NUM_WORDS * g_NUM_CHANNELS;
  localparam int c_CH_AW       = colibri_utils::downto_width(colibri_utils::log2ceil(g_NUM_WORDS));
  localparam int c_RAM_AW      = colibri_utils::downto_width(colibri_utils::log2ceil(c_TOTAL_WORDS));

  // Plain arrays avoid Verilator 5.020 struct-array element drops.
  logic                    mux_wren   [0:g_NUM_CHANNELS-1];
  logic [c_RAM_AW-1:0]     mux_wraddr [0:g_NUM_CHANNELS-1];
  logic [g_DATA_WIDTH-1:0] mux_wrdata [0:g_NUM_CHANNELS-1];
  logic                    mux_rden   [0:g_NUM_CHANNELS-1];
  logic [c_RAM_AW-1:0]     mux_rdaddr [0:g_NUM_CHANNELS-1];
  logic [g_DATA_WIDTH-1:0] mux_from   [0:g_NUM_CHANNELS-1];
  logic [g_DATA_WIDTH-1:0] mux_from_r [0:g_NUM_CHANNELS-1];
  logic [g_DATA_WIDTH-1:0] rddata;
  logic                    ram_wren;
  logic [c_RAM_AW-1:0]     ram_wraddr;
  logic [g_DATA_WIDTH-1:0] ram_wrdata;
  logic                    ram_rden;
  logic [c_RAM_AW-1:0]     ram_rdaddr;
  int mux_sel;
  int mux_sel_reg;
  logic rden_reg;

  initial begin
    mux_sel     = 0;
    mux_sel_reg = 0;
    rden_reg    = 1'b0;
    for (int k = 0; k < g_NUM_CHANNELS; k++) begin
      mux_from[k]   = '0;
      mux_from_r[k] = '0;
    end
  end

  for (genvar gi = 0; gi < g_NUM_CHANNELS; gi++) begin : gen_ctrl
    logic [c_CH_AW-1:0] wraddr;
    logic [c_CH_AW-1:0] rdaddr;
    logic [c_USEDW_W-1:0] wrusedw_ch;

    // verilator lint_off PINCONNECTEMPTY
    ram_fifo_ctrl #(
      .g_NUM_WORDS(g_NUM_WORDS),
      .g_INPUT_WIDTH(g_DATA_WIDTH),
      .g_OUTPUT_WIDTH(g_DATA_WIDTH),
      .g_ENABLE_FWFT(g_ENABLE_FWFT),
      .g_ENABLE_CDC(1'b0),
      .g_IMPL_STYLE(g_IMPL_STYLE)
    ) ram_fifo_ctrl_inst (
      .reset_i(reset_i),
      .wrclk_i(clk_i),
      .data_i(data_i[gi*g_DATA_WIDTH +: g_DATA_WIDTH]),
      .wrreq_i(wrreq_i[gi]),
      .wrusedw_o(wrusedw_ch),
      .wrempty_o(),
      .wrfull_o(full_o[gi]),
      .rdclk_i(clk_i),
      .rdreq_i(rdreq_i[gi]),
      .q_o(q_o[gi*g_DATA_WIDTH +: g_DATA_WIDTH]),
      .rdusedw_o(),
      .rdempty_o(empty_o[gi]),
      .rdfull_o(),
      .wren_o(mux_wren[gi]),
      .wraddr_o(wraddr),
      .wrdata_o(mux_wrdata[gi]),
      .rden_o(mux_rden[gi]),
      .rdaddr_o(rdaddr),
      // ch=0's TDM slot aligns with posedge clk_i, so its RAM read completes at
      // clk_ram_i +1 (mux_from[0]) rather than waiting a full slow cycle for
      // mux_from_r[0] to latch at mux_sel_reg == g_NUM_CHANNELS-1.
      .rddata_i((gi == 0) ? mux_from[0] : mux_from_r[gi])
    );
    // verilator lint_on PINCONNECTEMPTY

    assign usedw_o[gi*c_USEDW_W +: c_USEDW_W] = wrusedw_ch;
    assign mux_wraddr[gi] = c_RAM_AW'(wraddr) + c_RAM_AW'(gi * g_NUM_WORDS);
    assign mux_rdaddr[gi] = c_RAM_AW'(rdaddr) + c_RAM_AW'(gi * g_NUM_WORDS);
  end

  always_ff @(posedge clk_ram_i) begin : proc_mux_ch_select
    if (reset_i) begin
      mux_sel     <= 0;
      mux_sel_reg <= 0;
    end else begin
      mux_sel_reg <= mux_sel;
      mux_sel     <= colibri_utils::advance(mux_sel, g_NUM_CHANNELS - 1);
    end
  end

  // Compute ram_wrdata in a direct continuous assign so Verilator 5.020
  // schedules data_i updates into the comb/act region (inside the for-loop
  // always_comb it deferred ram_wrdata to the next clk_ram edge).
  assign ram_wrdata = (mux_sel >= 0 && mux_sel < g_NUM_CHANNELS)
                      ? data_i[mux_sel*g_DATA_WIDTH +: g_DATA_WIDTH]
                      : '0;

  always_comb begin : proc_mux_ram
    ram_wren   = 1'b0;
    ram_wraddr = '0;
    ram_rden   = 1'b0;
    ram_rdaddr = '0;
    for (int i = 0; i < g_NUM_CHANNELS; i++) begin
      if (i == mux_sel) begin
        ram_wren   = wrreq_i[i] & ~full_o[i] & ~reset_i;
        ram_wraddr = mux_wraddr[i];
        ram_rden   = mux_rden[i];
        ram_rdaddr = mux_rdaddr[i];
      end
    end
  end

  always_ff @(posedge clk_ram_i) begin : proc_absorb_latency
    if (reset_i) begin
      for (int k = 0; k < g_NUM_CHANNELS; k++) begin
        mux_from[k]   <= '0;
        mux_from_r[k] <= '0;
      end
      rden_reg <= 1'b0;
    end else begin
      rden_reg <= ram_rden;
      if (rden_reg) begin
        for (int k = 0; k < g_NUM_CHANNELS; k++) begin
          if (k == mux_sel_reg)
            mux_from[k] <= rddata;
        end
      end
      if (mux_sel_reg == (g_NUM_CHANNELS - 1)) begin
        for (int k = 0; k < g_NUM_CHANNELS; k++) begin
          if (rden_reg && (k == mux_sel_reg))
            mux_from_r[k] <= rddata;
          else
            mux_from_r[k] <= mux_from[k];
        end
      end
    end
  end

  simple_dpram #(
    .g_DATA_WIDTH(g_DATA_WIDTH),
    .g_N_WORDS(c_TOTAL_WORDS),
    .g_IMPL_STYLE(g_IMPL_STYLE)
  ) fifo_ram_inst (
    .wrclk_i(clk_ram_i),
    .wren_i(ram_wren),
    .wraddr_i(ram_wraddr),
    .wrdata_i(ram_wrdata),
    .rdclk_i(clk_ram_i),
    .rden_i(ram_rden),
    .rdaddr_i(ram_rdaddr),
    .rddata_o(rddata)
  );

endmodule
