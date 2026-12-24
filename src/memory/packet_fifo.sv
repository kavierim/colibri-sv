// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Modified: 2026-12-24, Kari Vierimaa, Kempele, Finland.
// Translated from VHDL to SystemVerilog.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

// Single-clock packet FIFO (legacy wrapper of packet_cc_fifo with
// g_USE_DUAL_CLOCKS=0, upstream v0.3).

`timescale 1ns/1ps

module packet_fifo #(
  parameter int g_MAX_PACKET_BYTES  = 256,
  parameter int g_NUM_PACKETS       = 4,
  parameter int g_USEDP_BITS        = colibri_utils::log2ceil(g_NUM_PACKETS) + 1,
  parameter bit g_ENABLE_SIZE_COUNT = 1'b1,
  parameter int g_PKT_SIZE_BITS     = colibri_utils::log2ceil(g_MAX_PACKET_BYTES) + 1,
  parameter int g_DATA_WIDTH        = 8
) (
  input  logic clk_i,
  input  logic reset_i,
  output logic full_o,
  output logic empty_o,
  output logic [g_USEDP_BITS-1:0] usedp_o,
  output logic snk_ready_o,
  input  logic snk_valid_i,
  input  logic snk_sop_i,
  input  logic snk_eop_i,
  input  logic [colibri_utils::downto_width(colibri_utils::log2ceil(g_DATA_WIDTH / 8))-1:0] snk_empty_i,
  input  logic [g_DATA_WIDTH-1:0] snk_data_i,
  input  logic src_ready_i,
  output logic src_valid_o,
  output logic src_sop_o,
  output logic src_eop_o,
  output logic [colibri_utils::downto_width(colibri_utils::log2ceil(g_DATA_WIDTH / 8))-1:0] src_empty_o,
  output logic [g_DATA_WIDTH-1:0] src_data_o,
  output logic [g_PKT_SIZE_BITS-1:0] src_size_o
);

  logic snk_ready;

  // verilator lint_off PINCONNECTEMPTY
  packet_cc_fifo #(
    .g_MAX_PACKET_BYTES(g_MAX_PACKET_BYTES),
    .g_NUM_PACKETS(g_NUM_PACKETS),
    .g_USEDP_BITS(g_USEDP_BITS),
    .g_ENABLE_SIZE_COUNT(g_ENABLE_SIZE_COUNT),
    .g_USE_DUAL_CLOCKS(1'b0),
    .g_PKT_SIZE_BITS(g_PKT_SIZE_BITS),
    .g_DATA_WIDTH(g_DATA_WIDTH)
  ) packet_cc_fifo_inst (
    .wrclk_i(clk_i),
    .reset_i(reset_i),
    .rdclk_i(clk_i),
    .wrusedp_o(),
    .rdusedp_o(usedp_o),
    .wrempty_o(),
    .wrfull_o(),
    .rdempty_o(empty_o),
    .rdfull_o(),
    .snk_ready_o(snk_ready),
    .snk_valid_i(snk_valid_i),
    .snk_sop_i(snk_sop_i),
    .snk_eop_i(snk_eop_i),
    .snk_empty_i(snk_empty_i),
    .snk_data_i(snk_data_i),
    .src_ready_i(src_ready_i),
    .src_valid_o(src_valid_o),
    .src_sop_o(src_sop_o),
    .src_eop_o(src_eop_o),
    .src_empty_o(src_empty_o),
    .src_data_o(src_data_o),
    .src_size_o(src_size_o)
  );
  // verilator lint_on PINCONNECTEMPTY

  assign snk_ready_o = snk_ready;
  assign full_o      = ~snk_ready;

endmodule
