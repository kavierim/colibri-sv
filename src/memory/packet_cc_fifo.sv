// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Modified: 2026-12-24, Kari Vierimaa, Kempele, Finland.
// Translated from VHDL to SystemVerilog.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

// Packet-based dual/single-clock FIFO (upstream v0.5).
// With g_USE_DUAL_CLOCKS=0, operates on wrclk_i without CDC logic.

`timescale 1ns/1ps

module packet_cc_fifo #(
  parameter int g_MAX_PACKET_BYTES  = 256,
  parameter int g_NUM_PACKETS       = 4,
  parameter int g_USEDP_BITS        = colibri_utils::log2ceil(g_NUM_PACKETS),
  parameter bit g_ENABLE_SIZE_COUNT = 1'b1,
  parameter bit g_USE_DUAL_CLOCKS   = 1'b1,
  parameter int g_PKT_SIZE_BITS     = colibri_utils::log2ceil(g_MAX_PACKET_BYTES) + 1,
  parameter int g_DATA_WIDTH        = 8
) (
  input  logic wrclk_i,
  input  logic reset_i,
  input  logic rdclk_i,
  output logic [colibri_utils::downto_width(g_USEDP_BITS)-1:0] wrusedp_o,
  output logic [colibri_utils::downto_width(g_USEDP_BITS)-1:0] rdusedp_o,
  output logic wrempty_o,
  output logic wrfull_o,
  output logic rdempty_o,
  output logic rdfull_o,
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

  localparam int c_PACKET_WORDS = colibri_utils::div_ceil(g_MAX_PACKET_BYTES * 8, g_DATA_WIDTH);
  localparam int c_EMPTY_W      = colibri_utils::downto_width(colibri_utils::log2ceil(g_DATA_WIDTH / 8));
  localparam int c_RECORD_BITS  = 1 + 1 + g_DATA_WIDTH + c_EMPTY_W;
  localparam int c_SIZE_W       = colibri_utils::log2ceil(g_MAX_PACKET_BYTES) + 1;
  localparam int c_PTR_W        = colibri_utils::downto_width(colibri_utils::log2ceil(g_NUM_PACKETS));
  localparam int c_USEDP_W      = colibri_utils::downto_width(g_USEDP_BITS);

  typedef struct packed {
    logic                    sop;
    logic                    eop;
    logic [c_EMPTY_W-1:0]    empty;
    logic [g_DATA_WIDTH-1:0] data;
  } record_t;

  // Packed: Yosys read_slang asserts on unpacked structs with int fields here.
  typedef struct packed {
    logic [31:0]                count;
    logic                       wreq;
    logic                       rreq;
    logic                       ready;
    logic                       valid;
    logic [g_PKT_SIZE_BITS-1:0] size;
    record_t                    orecord;
  } sig_t;

  function automatic logic [c_RECORD_BITS-1:0] record_to_slv(input record_t arg);
    return {arg.sop, arg.eop, arg.empty, arg.data};
  endfunction

  function automatic record_t slv_to_record(input logic [c_RECORD_BITS-1:0] arg);
    record_t v_res;
    v_res.sop   = arg[c_RECORD_BITS-1];
    v_res.eop   = arg[c_RECORD_BITS-2];
    v_res.empty = arg[g_DATA_WIDTH +: c_EMPTY_W];
    v_res.data  = arg[g_DATA_WIDTH-1:0];
    return v_res;
  endfunction

  // Local gray helpers: Yosys read_slang asserts when this module also uses
  // colibri_encoders::enc#(c_PTR_W) while an inner cc_fifo uses enc#(other W).
  function automatic logic [c_PTR_W-1:0] ptr_bin2gray(input logic [c_PTR_W-1:0] arg);
    if (c_PTR_W <= 1)
      return arg;
    return {1'b0, arg[c_PTR_W-1:1]} ^ arg;
  endfunction

  function automatic logic [c_PTR_W-1:0] ptr_gray2bin(input logic [c_PTR_W-1:0] arg);
    logic [c_PTR_W-1:0] v_ret;
    v_ret = arg;
    for (int i = c_PTR_W - 2; i >= 0; i--)
      v_ret[i] = v_ret[i+1] ^ v_ret[i];
    return v_ret;
  endfunction

  record_t rsnk;
  record_t rsrc;
  logic [c_RECORD_BITS-1:0] snk_rec_slv;
  logic [c_RECORD_BITS-1:0] src_rec_slv;
  logic fifo_empty;
  logic fifo_full;
  logic fifo_wreq;
  logic [31:0] wr_ptr;
  logic [31:0] rd_ptr;
  logic [31:0] rwr_ptr;
  logic [31:0] wrd_ptr;
  logic [31:0] int_rusedp;
  logic [31:0] int_wusedp;
  logic src_reset;
  logic [c_SIZE_W-1:0] int_size;
  logic size_empty;
  sig_t rreg;
  sig_t rcmb;

  initial begin
    wr_ptr = '0;
    rd_ptr = '0;
    rreg = '0;
  end

  if (g_USE_DUAL_CLOCKS) begin : gen_pointer_cdc
    logic [c_PTR_W-1:0] wr_ptr_gray;
    logic [c_PTR_W-1:0] rd_ptr_gray;
    logic [c_PTR_W-1:0] rwr_ptr_gray;
    logic [c_PTR_W-1:0] wrd_ptr_gray;

    synchro_reset #(
      .g_IN_POLARITY(1'b1),
      .g_OUT_POLARITY(1'b1),
      .g_DURATION(1)
    ) wr_synchro_reset (
      .clk_i(rdclk_i),
      .reset_i(reset_i),
      .reset_o(src_reset)
    );

    always_ff @(posedge wrclk_i) begin : proc_wr_ptr_gray
      wr_ptr_gray <= ptr_bin2gray(c_PTR_W'(wr_ptr));
    end

    always_ff @(posedge rdclk_i) begin : proc_rd_ptr_gray
      rd_ptr_gray <= ptr_bin2gray(c_PTR_W'(rd_ptr));
    end

    assign rwr_ptr = 32'(ptr_gray2bin(rwr_ptr_gray));
    assign wrd_ptr = 32'(ptr_gray2bin(wrd_ptr_gray));

    synchro #(
      .g_DATA_LENGTH(c_PTR_W),
      .g_NUM_STAGES(2)
    ) wr_ptr_synchro (
      .clk_i(rdclk_i),
      .reset_i(src_reset),
      .data_i(wr_ptr_gray),
      .data_o(rwr_ptr_gray)
    );

    synchro #(
      .g_DATA_LENGTH(c_PTR_W),
      .g_NUM_STAGES(2)
    ) rd_ptr_synchro (
      .clk_i(wrclk_i),
      .reset_i(reset_i),
      .data_i(rd_ptr_gray),
      .data_o(wrd_ptr_gray)
    );
  end else begin : gen_pointer_single
    // Single clock: no synchronization needed (rdclk_i unused).
    // verilator lint_off UNUSEDSIGNAL
    wire _unused_rdclk = rdclk_i;
    // verilator lint_on UNUSEDSIGNAL
    assign src_reset = reset_i;
    assign rwr_ptr   = wr_ptr;
    assign wrd_ptr   = rd_ptr;
  end

  assign int_wusedp = (wr_ptr < wrd_ptr) ? 32'(g_NUM_PACKETS) + wr_ptr - wrd_ptr : (wr_ptr - wrd_ptr);
  assign wrusedp_o  = c_USEDP_W'(int_wusedp);
  assign int_rusedp = (rwr_ptr < rd_ptr) ? 32'(g_NUM_PACKETS) + rwr_ptr - rd_ptr : (rwr_ptr - rd_ptr);
  assign rdusedp_o  = c_USEDP_W'(int_rusedp);
  assign wrfull_o   = (int_wusedp == 32'(g_NUM_PACKETS - 1));
  assign wrempty_o  = (int_wusedp == 32'(0));
  assign rdfull_o   = (int_rusedp == 32'(g_NUM_PACKETS - 1));
  assign rdempty_o  = (int_rusedp == 32'(0));

  assign rsnk.sop    = snk_sop_i;
  assign rsnk.eop    = snk_eop_i;
  assign rsnk.empty  = snk_empty_i;
  assign rsnk.data   = snk_data_i;
  assign snk_rec_slv = record_to_slv(rsnk);
  assign snk_ready_o = (!fifo_full && !wrfull_o);
  assign fifo_wreq   = snk_valid_i & snk_ready_o;

  always_ff @(posedge wrclk_i) begin : proc_cnt_packets
    if (reset_i)
      wr_ptr <= '0;
    else if (fifo_wreq && rsnk.eop) begin
      if (wr_ptr == 32'(g_NUM_PACKETS - 1))
        wr_ptr <= '0;
      else
        wr_ptr <= wr_ptr + 32'(1);
    end
  end

  if (g_USE_DUAL_CLOCKS) begin : gen_data_fifo_cc
    // Dummy sinks for unused cc_fifo status/peek ports (Yosys/slang).
    // verilator lint_off UNUSEDSIGNAL
    logic [colibri_utils::downto_width(colibri_utils::log2ceil(c_PACKET_WORDS * g_NUM_PACKETS))-1:0] cc_wrusedw_nc;
    logic [colibri_utils::downto_width(colibri_utils::log2ceil(c_PACKET_WORDS * g_NUM_PACKETS))-1:0] cc_rdusedw_nc;
    logic cc_wrempty_nc;
    logic cc_rdfull_nc;
    logic [c_RECORD_BITS-1:0] cc_wrq_nc;
    logic cc_wrq_valid_nc;
    // verilator lint_on UNUSEDSIGNAL

    cc_fifo #(
      .g_NUM_WORDS(c_PACKET_WORDS * g_NUM_PACKETS),
      .g_INPUT_WIDTH(c_RECORD_BITS),
      .g_OUTPUT_WIDTH(c_RECORD_BITS),
      .g_ENABLE_FWFT(1'b1)
    ) cc_fifo_inst (
      .wrclk_i(wrclk_i),
      .reset_i(reset_i),
      .rdclk_i(rdclk_i),
      .data_i(snk_rec_slv),
      .wrreq_i(fifo_wreq),
      .rdreq_i(rcmb.rreq),
      .q_o(src_rec_slv),
      .wrusedw_o(cc_wrusedw_nc),
      .rdusedw_o(cc_rdusedw_nc),
      .wrempty_o(cc_wrempty_nc),
      .wrfull_o(fifo_full),
      .rdempty_o(fifo_empty),
      .rdfull_o(cc_rdfull_nc),
      .wrq_o(cc_wrq_nc),
      .wrq_valid_o(cc_wrq_valid_nc)
    );
  end else begin : gen_data_fifo_sc
    // verilator lint_off UNUSEDSIGNAL
    logic [colibri_utils::log2ceil(c_PACKET_WORDS * g_NUM_PACKETS):0] sc_usedw_nc;
    // verilator lint_on UNUSEDSIGNAL

    fifo #(
      .g_NUM_WORDS(c_PACKET_WORDS * g_NUM_PACKETS),
      .g_INPUT_WIDTH(c_RECORD_BITS),
      .g_OUTPUT_WIDTH(c_RECORD_BITS),
      .g_ENABLE_FWFT(1'b1)
    ) sc_fifo_inst (
      .clk_i(wrclk_i),
      .reset_i(reset_i),
      .data_i(snk_rec_slv),
      .wrreq_i(fifo_wreq),
      .rdreq_i(rcmb.rreq),
      .q_o(src_rec_slv),
      .usedw_o(sc_usedw_nc),
      .empty_o(fifo_empty),
      .full_o(fifo_full)
    );
  end

  if (g_ENABLE_SIZE_COUNT) begin : gen_size_count_fifo
    logic [c_SIZE_W-1:0] cmb_size;
    logic [c_SIZE_W-1:0] reg_size;

    always_comb begin : proc_size_cnt_cmb
      logic [c_SIZE_W-1:0] v_int;
      v_int = reg_size;
      if (snk_valid_i && snk_ready_o) begin
        if (snk_sop_i)
          v_int = '0;
        v_int = v_int + c_SIZE_W'(g_DATA_WIDTH / 8);
        if (snk_eop_i)
          v_int = v_int - c_SIZE_W'(snk_empty_i);
      end
      cmb_size = v_int;
    end

    always_ff @(posedge wrclk_i) begin : proc_size_reg
      reg_size <= cmb_size;
    end

    if (g_USE_DUAL_CLOCKS) begin : gen_size_fifo_cc
      // verilator lint_off UNUSEDSIGNAL
      logic [colibri_utils::downto_width(colibri_utils::log2ceil(g_NUM_PACKETS))-1:0] sz_wrusedw_nc;
      logic [colibri_utils::downto_width(colibri_utils::log2ceil(g_NUM_PACKETS))-1:0] sz_rdusedw_nc;
      logic sz_wrempty_nc;
      logic sz_wrfull_nc;
      logic sz_rdfull_nc;
      logic [c_SIZE_W-1:0] sz_wrq_nc;
      logic sz_wrq_valid_nc;
      // verilator lint_on UNUSEDSIGNAL

      cc_fifo #(
        .g_NUM_WORDS(g_NUM_PACKETS),
        .g_INPUT_WIDTH(c_SIZE_W),
        .g_OUTPUT_WIDTH(c_SIZE_W),
        .g_ENABLE_FWFT(1'b1)
      ) size_fifo_inst (
        .wrclk_i(wrclk_i),
        .reset_i(reset_i),
        .rdclk_i(rdclk_i),
        .data_i(cmb_size),
        .wrreq_i(fifo_wreq & snk_eop_i),
        .rdreq_i(rcmb.rreq & rsrc.sop),
        .q_o(int_size),
        .wrusedw_o(sz_wrusedw_nc),
        .rdusedw_o(sz_rdusedw_nc),
        .wrempty_o(sz_wrempty_nc),
        .wrfull_o(sz_wrfull_nc),
        .rdempty_o(size_empty),
        .rdfull_o(sz_rdfull_nc),
        .wrq_o(sz_wrq_nc),
        .wrq_valid_o(sz_wrq_valid_nc)
      );
    end else begin : gen_size_fifo_sc
      // verilator lint_off UNUSEDSIGNAL
      logic [colibri_utils::log2ceil(g_NUM_PACKETS):0] sz_usedw_nc;
      logic sz_full_nc;
      // verilator lint_on UNUSEDSIGNAL

      fifo #(
        .g_NUM_WORDS(g_NUM_PACKETS),
        .g_INPUT_WIDTH(c_SIZE_W),
        .g_OUTPUT_WIDTH(c_SIZE_W),
        .g_ENABLE_FWFT(1'b1)
      ) size_sc_fifo_inst (
        .clk_i(wrclk_i),
        .reset_i(reset_i),
        .data_i(cmb_size),
        .wrreq_i(fifo_wreq & snk_eop_i),
        .rdreq_i(rcmb.rreq & rsrc.sop),
        .q_o(int_size),
        .usedw_o(sz_usedw_nc),
        .empty_o(size_empty),
        .full_o(sz_full_nc)
      );
    end
  end else begin : gen_size_tieoff
    assign int_size   = '0;
    assign size_empty = 1'b0;
  end

  assign rsrc = slv_to_record(src_rec_slv);

  if (g_USE_DUAL_CLOCKS) begin : gen_read_clk_cc
    always_ff @(posedge rdclk_i) begin : proc_reg
      rreg <= rcmb;
    end
  end else begin : gen_read_clk_sc
    always_ff @(posedge wrclk_i) begin : proc_reg
      rreg <= rcmb;
    end
  end

  always_comb begin : proc_read_logic
    sig_t v_int;
    v_int      = rreg;
    v_int.rreq = 1'b0;

    if (src_ready_i && rreg.valid)
      v_int.valid = 1'b0;

    // The size of a packet must be available before its first word is read.
    if (!v_int.valid && !fifo_empty && !rdempty_o && (!rsrc.sop || !size_empty)) begin
      v_int.rreq    = 1'b1;
      v_int.valid   = 1'b1;
      v_int.orecord = rsrc;
      if (rsrc.sop)
        v_int.size = g_PKT_SIZE_BITS'(int_size);
      if (rsrc.eop) begin
        if (rd_ptr == 32'(g_NUM_PACKETS - 1))
          v_int.count = '0;
        else
          v_int.count = rreg.count + 32'(1);
      end
    end

    if (src_reset)
      v_int = '0;

    rcmb = v_int;
  end

  assign rd_ptr      = rreg.count;
  assign src_sop_o   = rreg.orecord.sop;
  assign src_eop_o   = rreg.orecord.eop;
  assign src_empty_o = rreg.orecord.empty;
  assign src_data_o  = rreg.orecord.data;
  assign src_valid_o = rreg.valid;
  assign src_size_o  = rreg.valid ? rreg.size : '0;

endmodule
