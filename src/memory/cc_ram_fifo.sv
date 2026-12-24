// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Modified: 2026-12-24, Kari Vierimaa, Kempele, Finland.
// Translated from VHDL to SystemVerilog.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

// Dual-clock FIFO built around ram_fifo_ctrl and simple_dpram.
// Upstream v0.2 separated the controller logic into ram_fifo_ctrl.

`timescale 1ns/1ps

module cc_ram_fifo #(
  parameter int g_NUM_WORDS    = 4,
  parameter int g_INPUT_WIDTH  = 8,
  parameter int g_OUTPUT_WIDTH = g_INPUT_WIDTH,
  parameter bit g_ENABLE_FWFT  = 1'b0,
  parameter int g_INPUT_USEDW_WIDTH = colibri_utils::log2ceil(
    colibri_utils::maximum(g_INPUT_WIDTH, g_OUTPUT_WIDTH) * g_NUM_WORDS / g_INPUT_WIDTH
  ),
  parameter int g_OUTPUT_USEDW_WIDTH = colibri_utils::log2ceil(
    colibri_utils::maximum(g_INPUT_WIDTH, g_OUTPUT_WIDTH) * g_NUM_WORDS / g_OUTPUT_WIDTH
  ),
  parameter colibri_utils::compiler_t g_IMPL_STYLE = colibri_utils::get_compiler()
) (
  input  logic reset_i,
  input  logic wrclk_i,
  input  logic [g_INPUT_WIDTH-1:0] data_i,
  input  logic wrreq_i,
  output logic [colibri_utils::downto_width(g_INPUT_USEDW_WIDTH)-1:0] wrusedw_o,
  output logic wrempty_o,
  output logic wrfull_o,
  input  logic rdclk_i,
  input  logic rdreq_i,
  output logic [g_OUTPUT_WIDTH-1:0] q_o,
  output logic [colibri_utils::downto_width(g_OUTPUT_USEDW_WIDTH)-1:0] rdusedw_o,
  output logic rdempty_o,
  output logic rdfull_o
);

  localparam int c_MEM_WIDTH = colibri_utils::minimum(g_INPUT_WIDTH, g_OUTPUT_WIDTH);
  localparam int c_MEM_DEPTH = colibri_utils::maximum(g_INPUT_WIDTH, g_OUTPUT_WIDTH) / c_MEM_WIDTH * g_NUM_WORDS;
  localparam int c_WR_RATIO  = g_INPUT_WIDTH / c_MEM_WIDTH;
  localparam int c_RD_RATIO  = g_OUTPUT_WIDTH / c_MEM_WIDTH;
  localparam int c_WR_WORDS  = c_MEM_DEPTH / c_WR_RATIO;
  localparam int c_RD_WORDS  = c_MEM_DEPTH / c_RD_RATIO;
  localparam int c_WR_PTR_W  = colibri_utils::downto_width(colibri_utils::log2ceil(c_WR_WORDS));
  localparam int c_RD_PTR_W  = colibri_utils::downto_width(colibri_utils::log2ceil(c_RD_WORDS));

  logic wren;
  logic [c_WR_PTR_W-1:0] wraddr;
  logic [g_INPUT_WIDTH-1:0] wrdata;
  logic rden;
  logic [c_RD_PTR_W-1:0] rdaddr;
  logic [g_OUTPUT_WIDTH-1:0] rddata;

  ram_fifo_ctrl #(
    .g_NUM_WORDS(g_NUM_WORDS),
    .g_INPUT_WIDTH(g_INPUT_WIDTH),
    .g_OUTPUT_WIDTH(g_OUTPUT_WIDTH),
    .g_ENABLE_FWFT(g_ENABLE_FWFT),
    .g_INPUT_USEDW_WIDTH(g_INPUT_USEDW_WIDTH),
    .g_OUTPUT_USEDW_WIDTH(g_OUTPUT_USEDW_WIDTH),
    .g_ENABLE_CDC(1'b1),
    .g_IMPL_STYLE(g_IMPL_STYLE)
  ) ram_fifo_ctrl_inst (
    .reset_i(reset_i),
    .wrclk_i(wrclk_i),
    .data_i(data_i),
    .wrreq_i(wrreq_i),
    .wrusedw_o(wrusedw_o),
    .wrempty_o(wrempty_o),
    .wrfull_o(wrfull_o),
    .rdclk_i(rdclk_i),
    .rdreq_i(rdreq_i),
    .q_o(q_o),
    .rdusedw_o(rdusedw_o),
    .rdempty_o(rdempty_o),
    .rdfull_o(rdfull_o),
    .wren_o(wren),
    .wraddr_o(wraddr),
    .wrdata_o(wrdata),
    .rden_o(rden),
    .rdaddr_o(rdaddr),
    .rddata_i(rddata)
  );

  simple_dpram #(
    .g_A_DATA_WIDTH(g_INPUT_WIDTH),
    .g_B_DATA_WIDTH(g_OUTPUT_WIDTH),
    .g_N_WORDS(g_NUM_WORDS),
    .g_A_ADDR_WIDTH(c_WR_PTR_W),
    .g_B_ADDR_WIDTH(c_RD_PTR_W),
    .g_IMPL_STYLE(g_IMPL_STYLE)
  ) fifo_ram_inst (
    .wrclk_i(wrclk_i),
    .wren_i(wren),
    .wraddr_i(wraddr),
    .wrdata_i(wrdata),
    .rdclk_i(rdclk_i),
    .rden_i(rden),
    .rdaddr_i(rdaddr),
    .rddata_o(rddata)
  );

endmodule
