// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Modified: 2026-12-24, Kari Vierimaa, Kempele, Finland.
// Translated from VHDL to SystemVerilog.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

// FIFO with TDM Pumping.
// Slices a wide g_DATA_WIDTH word into c_RATIO narrow g_RAM_WIDTH words
// transferred on a faster integer-multiple clock clk_ram_i.

`timescale 1ns/1ps

module fifo_pump #(
  parameter int g_NUM_WORDS    = 4,
  parameter int g_DATA_WIDTH   = 32,
  parameter int g_RAM_WIDTH    = g_DATA_WIDTH,
  parameter bit g_ENABLE_FWFT  = 1'b0,
  parameter int g_USEDW_WIDTH  = colibri_utils::log2ceil(g_NUM_WORDS),
  localparam int c_USEDW_W = colibri_utils::downto_width(g_USEDW_WIDTH)
) (
  input  logic reset_i,
  input  logic clk_i,
  input  logic clk_ram_i,
  input  logic [g_DATA_WIDTH-1:0] data_i,
  input  logic wrreq_i,
  input  logic rdreq_i,
  output logic [g_DATA_WIDTH-1:0] q_o,
  output logic [c_USEDW_W-1:0] usedw_o,
  output logic empty_o,
  output logic full_o
);

  localparam int c_WIDTH  = g_RAM_WIDTH;
  localparam int c_RATIO  = colibri_utils::div_ceil(g_DATA_WIDTH, c_WIDTH);
  localparam int c_WORDS  = g_NUM_WORDS * c_RATIO;
  localparam int c_WDAT_W = c_WIDTH * c_RATIO;

  logic [c_WDAT_W-1:0] wdat;
  logic [c_WDAT_W-1:0] rdat;
  logic [c_WDAT_W-1:0] rrdat;
  logic [c_WIDTH-1:0]  data;
  int wptr;
  int rptr;
  int rrptr;
  logic [c_WIDTH-1:0] q;
  logic wr_safe;
  logic rrd_safe;
  logic rd_safe;
  logic fifo_empty;
  logic fifo_full;
  logic reg_empty;
  logic reg_full;
  logic slow_clk_rising;
  logic clk_level;
  logic clk_level_reg;
  logic int_empty;

  // usedw_o is undriven in upstream VHDL.
  assign usedw_o = '0;

  initial begin
    wptr          = 0;
    rptr          = 0;
    rrptr         = 0;
    rrdat         = '0;
    rrd_safe      = 1'b0;
    clk_level     = 1'b0;
    clk_level_reg = 1'b0;
    reg_full      = 1'b1;
    reg_empty     = 1'b1;
  end

  assign wr_safe = wrreq_i & ~full_o;

  always_ff @(posedge clk_ram_i) begin : proc_to_tdm
    if (reset_i)
      wptr <= 0;
    else if (wr_safe)
      wptr <= colibri_utils::advance(wptr, c_RATIO - 1);
  end

  // Zero-pad input up to c_RATIO * c_WIDTH (equivalent to VHDL pad_zero).
  assign wdat = c_WDAT_W'(data_i);

  always_comb begin : proc_mux
    data = '0;
    for (int i = 0; i < c_RATIO; i++) begin
      if (i == wptr)
        data = wdat[i*c_WIDTH +: c_WIDTH];
    end
  end

  // usedw_o left open in upstream VHDL.
  // verilator lint_off PINCONNECTEMPTY
  fifo #(
    .g_NUM_WORDS(c_WORDS),
    .g_INPUT_WIDTH(c_WIDTH),
    .g_OUTPUT_WIDTH(c_WIDTH),
    .g_ENABLE_FWFT(1'b0)
  ) fast_fifo_inst (
    .clk_i(clk_ram_i),
    .reset_i(reset_i),
    .data_i(data),
    .wrreq_i(wr_safe),
    .rdreq_i(rd_safe),
    .q_o(q),
    .usedw_o(),
    .empty_o(fifo_empty),
    .full_o(fifo_full)
  );
  // verilator lint_on PINCONNECTEMPTY

  always_ff @(posedge clk_i) begin : proc_div_clk
    if (reset_i)
      clk_level <= 1'b0;
    else
      clk_level <= ~clk_level;
  end

  always_ff @(posedge clk_ram_i) begin : proc_reg_to_slow_clk
    if (reset_i) begin
      clk_level_reg <= 1'b0;
      reg_full      <= 1'b1;
      reg_empty     <= 1'b1;
    end else begin
      clk_level_reg <= clk_level;
      if (slow_clk_rising) begin
        reg_full  <= fifo_full;
        reg_empty <= fifo_empty;
      end
    end
  end

  assign slow_clk_rising = clk_level ^ clk_level_reg;
  assign int_empty       = slow_clk_rising ? fifo_empty : reg_empty;
  assign full_o          = slow_clk_rising ? fifo_full  : reg_full;

  always_ff @(posedge clk_ram_i) begin : proc_from_tdm
    if (reset_i)
      rptr <= 0;
    else if (rd_safe)
      rptr <= colibri_utils::advance(rptr, c_RATIO - 1);
  end

  always_ff @(posedge clk_ram_i) begin : proc_rd_pipe
    rrptr    <= rptr;
    rrd_safe <= rd_safe;
  end

  always_comb begin : proc_demux
    rdat = rrdat;
    if (rrd_safe) begin
      for (int i = 0; i < c_RATIO; i++) begin
        if (i == rrptr)
          rdat[i*c_WIDTH +: c_WIDTH] = q;
      end
    end
    if (reset_i)
      rdat = '0;
  end

  always_ff @(posedge clk_ram_i) begin : proc_rrdat
    rrdat <= rdat;
  end

  assign q_o = rdat[g_DATA_WIDTH-1:0];

  if (g_ENABLE_FWFT) begin : gen_stream_fifo
    logic reg_valid;
    logic cmb_valid;
    logic int_rdreq;
    initial reg_valid = 1'b0;

    always_comb begin : proc_fifo_stream_cmb
      logic v_valid;
      v_valid = reg_valid;
      if (rdreq_i && reg_valid)
        v_valid = 1'b0;
      if (!int_empty && !v_valid) begin
        int_rdreq = 1'b1;
        v_valid   = 1'b1;
      end else begin
        int_rdreq = 1'b0;
      end
      if (reset_i)
        v_valid = 1'b0;
      cmb_valid = v_valid;
    end

    always_ff @(posedge clk_i) begin : proc_reg_valid
      reg_valid <= cmb_valid;
    end

    assign empty_o = ~reg_valid;
    assign rd_safe = int_rdreq;
  end else begin : gen_no_stream
    assign empty_o = int_empty;
    assign rd_safe = rdreq_i & ~int_empty;
  end

endmodule
