// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Modified: 2026-12-24, Kari Vierimaa, Kempele, Finland.
// Translated from VHDL to SystemVerilog.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

// Clock Domain Boundary Synchronizer for sparse data streams.
// Low-area alternative to cc_fifo when consecutive snk_valid_i pulses are
// separated by enough destination clock cycles (rate <= 1 / ((g_NUM_STAGES+1) * T_src)).

`timescale 1ns/1ps

module synchro_stream #(
  parameter int g_DATA_WIDTH = 8,
  parameter int g_NUM_STAGES = 2
) (
  input  logic                    snk_clk_i,
  input  logic                    src_clk_i,
  input  logic                    reset_i,
  input  logic [g_DATA_WIDTH-1:0] snk_data_i,
  input  logic                    snk_valid_i,
  output logic [g_DATA_WIDTH-1:0] src_data_o,
  output logic                    src_valid_o
);

  if (g_NUM_STAGES < 2) begin : gen_stage_check
    $error("ERROR: g_NUM_STAGES must be at least 2");
  end

  logic snk_reset;
  logic src_reset;
  logic snk_level;
  logic src_level;
  logic src_level_reg;

  (* preserve, async_reg, dont_touch,
     altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION \"FORCED IF ASYNCHRONOUS\"" *)
  logic [g_DATA_WIDTH-1:0] snk_data = '0;

  (* preserve, async_reg, dont_touch,
     altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION \"FORCED IF ASYNCHRONOUS\"" *)
  logic [g_DATA_WIDTH-1:0] src_data = '0;

  always_ff @(posedge snk_clk_i) begin : proc_snk
    if (snk_reset) begin
      snk_level <= 1'b0;
    end else if (snk_valid_i) begin
      snk_data  <= snk_data_i;
      snk_level <= ~snk_level;
    end
  end

  always_ff @(posedge src_clk_i) begin : proc_src
    if (src_reset) begin
      src_level_reg <= 1'b0;
      src_valid_o   <= 1'b0;
      src_data      <= '0;
    end else begin
      src_level_reg <= src_level;
      src_valid_o   <= 1'b0;
      if (src_level ^ src_level_reg) begin
        src_valid_o <= 1'b1;
        src_data    <= snk_data;
      end
    end
  end

  assign src_data_o = src_data;

  synchro #(
    .g_DATA_LENGTH(1),
    .g_INIT_VALUE(1'b0),
    .g_NUM_STAGES(g_NUM_STAGES)
  ) sync_level_inst (
    .clk_i(src_clk_i),
    .reset_i(src_reset),
    .data_i(snk_level),
    .data_o(src_level)
  );

  synchro_reset snk_reset_inst (
    .clk_i(snk_clk_i),
    .reset_i(reset_i),
    .reset_o(snk_reset)
  );

  synchro_reset src_reset_inst (
    .clk_i(src_clk_i),
    .reset_i(reset_i),
    .reset_o(src_reset)
  );

endmodule
