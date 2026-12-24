// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Modified: 2026-12-24, Kari Vierimaa, Kempele, Finland.
// Translated from VHDL to SystemVerilog.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

// Packet Dispatcher / Demultiplexer.
// Routes an Avalon-ST packet stream to one of g_NUM_OUTPUTS outputs (or drops
// it when sel_i == g_NUM_OUTPUTS), sampled at SOP.
// Deviation from VHDL: VHDL-2008 generic function `g_select_function` is
// replaced by exporting `pipe_hdr_o` and accepting `sel_i` (0..g_NUM_OUTPUTS).
// Output arrays are packed to stay consistent with SV/Verilator conventions.

`timescale 1ns/1ps

module packet_demux #(
  parameter int g_NUM_OUTPUTS       = 3,
  parameter int g_DATA_WIDTH        = 32,
  parameter int g_HEADER_WIDTH      = 8,
  parameter bit g_REGISTER_DATAPATH = 1'b0,
  localparam int c_EMPTY_W = colibri_types::avst_empty_width(g_DATA_WIDTH, 8),
  localparam int c_SEL_W   = colibri_utils::downto_width(colibri_utils::log2ceil(g_NUM_OUTPUTS + 1))
) (
  input  logic                                clk_i,
  input  logic                                reset_i,
  input  logic                                snk_sop_i,
  input  logic                                snk_eop_i,
  input  logic                                snk_valid_i,
  output logic                                snk_ready_o,
  input  logic [g_DATA_WIDTH-1:0]             snk_data_i,
  input  logic [c_EMPTY_W-1:0]                snk_empty_i,
  input  logic [g_HEADER_WIDTH-1:0]           snk_header_i,
  output logic [g_HEADER_WIDTH-1:0]           pipe_hdr_o,
  input  logic [c_SEL_W-1:0]                  sel_i,
  output logic [g_NUM_OUTPUTS-1:0]            src_sop_o,
  output logic [g_NUM_OUTPUTS-1:0]            src_eop_o,
  output logic [g_NUM_OUTPUTS-1:0]            src_valid_o,
  input  logic [g_NUM_OUTPUTS-1:0]            src_ready_i,
  output logic [g_NUM_OUTPUTS*g_DATA_WIDTH-1:0] src_data_o,
  output logic [g_NUM_OUTPUTS*c_EMPTY_W-1:0]    src_empty_o
);

  `COLIBRI_AVST_MASTER_T(avst_m_t, g_DATA_WIDTH, c_EMPTY_W);

  typedef struct packed {
    avst_m_t                    avst;
    logic [g_HEADER_WIDTH-1:0]  hdr;
  } buf_t;

  typedef struct packed {
    logic [c_SEL_W-1:0] sel;
    logic               enable;
  } sig_t;

  localparam int c_BUF_W = $bits(buf_t);
  localparam sig_t c_SIG_INIT = '{sel: c_SEL_W'(g_NUM_OUTPUTS), enable: 1'b0};

  logic [c_BUF_W-1:0] pipe_vec;
  buf_t pipe;
  sig_t rreg;
  sig_t rcmb;
  logic int_ready;

  initial rreg = c_SIG_INIT;

  // Flat vector with stream_buffer avoids Verilator 5.020 struct-param bugs.
  // verilator lint_off PINCONNECTEMPTY
  stream_buffer #(
    .g_DATA_WIDTH(c_BUF_W),
    .g_REGISTER_DATAPATH(g_REGISTER_DATAPATH)
  ) stream_buffer_generic_inst (
    .reset_i(reset_i),
    .clk_i(clk_i),
    .snk_data_i({snk_data_i, snk_empty_i, snk_sop_i, snk_eop_i, snk_valid_i, snk_header_i}),
    .snk_valid_i(snk_valid_i),
    .snk_ready_o(snk_ready_o),
    .src_data_o(pipe_vec),
    .src_ready_i(int_ready),
    .src_valid_o()
  );
  // verilator lint_on PINCONNECTEMPTY

  assign pipe = buf_t'(pipe_vec);

  assign pipe_hdr_o = pipe.hdr;

  always_ff @(posedge clk_i) begin : proc_reg
    rreg <= rcmb;
  end

  always_comb begin : proc_select
    sig_t v_int;
    v_int = rreg;

    if (pipe.avst.valid && pipe.avst.sop) begin
      v_int.sel    = sel_i;
      v_int.enable = 1'b1;
    end

    if (pipe.avst.valid && pipe.avst.eop && int_ready) begin
      v_int.enable = 1'b0;
      v_int.sel    = c_SEL_W'(g_NUM_OUTPUTS);
    end

    if (reset_i)
      v_int = c_SIG_INIT;

    rcmb = v_int;
  end

  always_comb begin : proc_ready
    int_ready = rreg.enable;
    for (int i = 0; i < g_NUM_OUTPUTS; i++) begin
      if (rreg.sel == c_SEL_W'(i))
        int_ready = src_ready_i[i];
    end
  end

  for (genvar gi = 0; gi < g_NUM_OUTPUTS; gi++) begin : gen_out_map
    wire sel_hit = (rreg.sel == c_SEL_W'(gi));
    assign src_data_o[gi*g_DATA_WIDTH +: g_DATA_WIDTH] = sel_hit ? pipe.avst.data  : '0;
    assign src_empty_o[gi*c_EMPTY_W +: c_EMPTY_W]      = sel_hit ? pipe.avst.empty : '0;
    assign src_sop_o[gi]   = sel_hit ? pipe.avst.sop   : 1'b0;
    assign src_eop_o[gi]   = sel_hit ? pipe.avst.eop   : 1'b0;
    assign src_valid_o[gi] = sel_hit ? pipe.avst.valid : 1'b0;
  end

endmodule
