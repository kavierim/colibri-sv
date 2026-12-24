// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Modified: 2026-09-25, Kari Vierimaa, Kempele, Finland.
// Translated from VHDL to SystemVerilog.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 3fa784121ccea86d9e65b2e0dc08d2a3327f5f2f

// Interleaves Avalon-ST streams into one stream and tags the source with
// src_channel_o. Packets already in flight win; otherwise the grant rotates.
// g_INTERLEAVE_WORDS selects word interleaving or whole-packet boundaries.

`timescale 1ns/1ps

// verilator lint_off MULTITOP
module interleaver #(
  parameter int unsigned g_NUM_INPUTS        = 3,
  parameter int unsigned g_DATA_WIDTH        = 32,
  parameter bit          g_INTERLEAVE_WORDS  = 1'b0,
  parameter bit          g_REGISTER_DATAPATH = 1'b0,
  localparam int c_DATA_W  = int'(g_DATA_WIDTH),
  localparam int c_CH_W    = colibri_utils::downto_width(colibri_utils::log2ceil(int'(g_NUM_INPUTS))),
  localparam int c_EMPTY_W = colibri_types::avst_empty_width(c_DATA_W, 8)
) (
  input  logic                         clk_i,
  input  logic                         reset_i,
  input  logic [g_NUM_INPUTS-1:0]      snk_sop_i,
  input  logic [g_NUM_INPUTS-1:0]      snk_eop_i,
  input  logic [g_NUM_INPUTS-1:0]      snk_valid_i,
  output logic [g_NUM_INPUTS-1:0]      snk_ready_o,
  // Packed, not an unpacked array. An unpacked array input is copied once
  // at reset under this simulator, so later beats stay zero.
  input  logic [g_NUM_INPUTS*c_DATA_W-1:0]  snk_data_i,
  input  logic [g_NUM_INPUTS*c_EMPTY_W-1:0] snk_empty_i,
  output logic                         src_sop_o,
  output logic                         src_eop_o,
  output logic                         src_valid_o,
  input  logic                         src_ready_i,
  output logic [c_DATA_W-1:0]          src_data_o,
  output logic [c_EMPTY_W-1:0]         src_empty_o,
  output logic [c_CH_W-1:0]            src_channel_o
);

  localparam int c_NO_CHANNEL  = int'(g_NUM_INPUTS);
  // Wide enough for the "no channel" code. An int field in this packed
  // struct makes Verilator compare the whole record.
  localparam int c_SEL_W = colibri_utils::downto_width(colibri_utils::log2ceil(c_NO_CHANNEL + 1));

  `COLIBRI_AVST_MASTER_T(avst_m_t, c_DATA_W, c_EMPTY_W);

  localparam avst_m_t c_AVST_INIT = '{
    sop:   1'b0,
    eop:   1'b0,
    valid: 1'b0,
    data:  '0,
    empty: '0
  };

  // VHDL record field `priority` is a SystemVerilog keyword.
  typedef struct packed {
    avst_m_t                 avst;
    logic [g_NUM_INPUTS-1:0] ready;
    logic [g_NUM_INPUTS-1:0] inpacket;
    logic [g_NUM_INPUTS-1:0] rr_priority;
    logic [c_SEL_W-1:0]      channel;
  } sig_t;

  function automatic sig_t sig_init();
    sig_t v;
    v.avst        = c_AVST_INIT;
    v.ready       = '0;
    v.inpacket    = '0;
    v.rr_priority = '0;
    v.rr_priority[0] = 1'b1;
    v.channel     = c_SEL_W'(c_NO_CHANNEL);
    return v;
  endfunction

  function automatic logic [c_SEL_W-1:0] select_channel(
    input logic [g_NUM_INPUTS-1:0] valid,
    input logic [g_NUM_INPUTS-1:0] inpacket,
    input logic [g_NUM_INPUTS-1:0] rr_priority
  );
    for (int i = 0; i < g_NUM_INPUTS; i++) begin
      if (valid[i] == 1'b1 && inpacket[i] == 1'b1)
        return c_SEL_W'(i);
    end
    for (int i = 0; i < g_NUM_INPUTS; i++) begin
      if (valid[i] == 1'b1 && rr_priority[i] == 1'b1)
        return c_SEL_W'(i);
    end
    for (int i = 0; i < g_NUM_INPUTS; i++) begin
      if (valid[i] == 1'b1)
        return c_SEL_W'(i);
    end
    return c_SEL_W'(c_NO_CHANNEL);
  endfunction

  function automatic logic [g_NUM_INPUTS-1:0] rotate_priority(
    input logic [g_NUM_INPUTS-1:0] value
  );
    logic [g_NUM_INPUTS-1:0] rotated;
    for (int k = 0; k < g_NUM_INPUTS; k++)
      rotated[(k + 1) % int'(g_NUM_INPUTS)] = value[k];
    return rotated;
  endfunction

  localparam int c_AVST_W = c_DATA_W + c_EMPTY_W + 3;

  // Read snk_data_i directly inside proc_main_cmb and always_ff (matches
  // muxed_ram_fifo workaround for Verilator 5.020 sliced-port scheduling).
  logic [g_NUM_INPUTS-1:0] buf_ready;
  logic [c_AVST_W-1:0]     buf_skid  [0:g_NUM_INPUTS-1];
  logic [c_AVST_W-1:0]     reg_data  [0:g_NUM_INPUTS-1];
  logic [g_NUM_INPUTS-1:0] int_valid;
  sig_t                    rreg;
  sig_t                    rcmb;

  initial begin
    rreg      = sig_init();
    buf_ready = '1;
    for (int k = 0; k < g_NUM_INPUTS; k++) begin
      buf_skid[k] = '0;
      reg_data[k] = '0;
    end
  end

  if (!g_REGISTER_DATAPATH) begin : gen_skid_mode
    for (genvar gi = 0; gi < g_NUM_INPUTS; gi++) begin : gen_in_bufs
      always_ff @(posedge clk_i) begin : proc_skid
        if (reset_i) begin
          buf_ready[gi] <= 1'b1;
        end else if (buf_ready[gi]) begin
          if (!rcmb.ready[gi] && snk_valid_i[gi]) begin
            buf_skid[gi] <= {snk_data_i[gi*c_DATA_W +: c_DATA_W],
                             snk_empty_i[gi*c_EMPTY_W +: c_EMPTY_W],
                             snk_sop_i[gi],
                             snk_eop_i[gi],
                             snk_valid_i[gi]};
            buf_ready[gi] <= 1'b0;
          end
        end else if (rcmb.ready[gi]) begin
          buf_ready[gi] <= 1'b1;
        end
      end
      assign int_valid[gi] = (!buf_ready[gi] && !reset_i) ? 1'b1 : (snk_valid_i[gi] && !reset_i);
    end
  end else begin : gen_pipe_mode
    logic [g_NUM_INPUTS-1:0] reg_valid;
    logic [g_NUM_INPUTS-1:0] skid_valid;
    initial begin
      reg_valid  = '0;
      skid_valid = '0;
    end
    for (genvar gi = 0; gi < g_NUM_INPUTS; gi++) begin : gen_in_bufs
      always_ff @(posedge clk_i) begin : proc_pipe
        if (reset_i) begin
          buf_ready[gi]  <= 1'b1;
          reg_valid[gi]  <= 1'b0;
          skid_valid[gi] <= 1'b0;
        end else if (buf_ready[gi]) begin
          if (reg_valid[gi] && !rcmb.ready[gi]) begin
            buf_skid[gi] <= {snk_data_i[gi*c_DATA_W +: c_DATA_W],
                             snk_empty_i[gi*c_EMPTY_W +: c_EMPTY_W],
                             snk_sop_i[gi],
                             snk_eop_i[gi],
                             snk_valid_i[gi]};
            skid_valid[gi] <= snk_valid_i[gi];
            buf_ready[gi]  <= 1'b0;
          end else begin
            reg_data[gi] <= {snk_data_i[gi*c_DATA_W +: c_DATA_W],
                             snk_empty_i[gi*c_EMPTY_W +: c_EMPTY_W],
                             snk_sop_i[gi],
                             snk_eop_i[gi],
                             snk_valid_i[gi]};
            reg_valid[gi] <= snk_valid_i[gi];
          end
        end else if (!reg_valid[gi] || rcmb.ready[gi]) begin
          reg_data[gi]  <= buf_skid[gi];
          reg_valid[gi] <= skid_valid[gi];
          buf_ready[gi] <= 1'b1;
        end
      end
      assign int_valid[gi] = reg_valid[gi];
    end
  end

  assign snk_ready_o = buf_ready;

  always_ff @(posedge clk_i) begin : proc_reg
    rreg <= rcmb;
  end

  always_comb begin : proc_main_cmb
    sig_t                    v_int;
    logic [g_NUM_INPUTS:0]   v_valid;
    avst_m_t                 v_sel_avst;

    v_int      = rreg;
    v_valid    = {1'b0, int_valid};
    v_sel_avst = c_AVST_INIT;

    // Output word is consumed.
    if (src_ready_i && rreg.avst.valid) begin
      v_int.avst = c_AVST_INIT;
      if (g_INTERLEAVE_WORDS)
        v_int.channel = c_SEL_W'(c_NO_CHANNEL);
    end

    v_int.ready = '0;

    // If output register is free.
    if (v_int.avst.valid == 1'b0) begin
      if (g_INTERLEAVE_WORDS) begin
        v_int.channel = select_channel(int_valid, rreg.inpacket, rreg.rr_priority);
      end else if (rreg.channel != c_SEL_W'(c_NO_CHANNEL) && rreg.inpacket[rreg.channel] == 1'b1) begin
        v_int.channel = rreg.channel;
      end else begin
        v_int.channel = select_channel(int_valid, rreg.inpacket, rreg.rr_priority);
      end

      if (v_int.channel != c_SEL_W'(c_NO_CHANNEL)) begin
        for (int i = 0; i < g_NUM_INPUTS; i++) begin
          if (v_int.channel == c_SEL_W'(i)) begin
            if (!g_REGISTER_DATAPATH) begin
              if (buf_ready[i]) begin
                v_sel_avst.data  = snk_data_i[i*c_DATA_W +: c_DATA_W];
                v_sel_avst.empty = snk_empty_i[i*c_EMPTY_W +: c_EMPTY_W];
                v_sel_avst.sop   = snk_sop_i[i];
                v_sel_avst.eop   = snk_eop_i[i];
                v_sel_avst.valid = snk_valid_i[i];
              end else begin
                v_sel_avst = avst_m_t'(buf_skid[i]);
              end
            end else begin
              v_sel_avst = avst_m_t'(reg_data[i]);
            end
          end
        end
        v_sel_avst.valid           = v_valid[v_int.channel];
        v_int.ready[v_int.channel] = 1'b1;
        v_int.avst                 = v_sel_avst;
      end else begin
        v_int.ready = rreg.rr_priority;
      end

      if (v_valid[v_int.channel] == 1'b1) begin
        if (v_sel_avst.eop == 1'b1) begin
          v_int.inpacket[v_int.channel] = 1'b0;
          v_int.rr_priority = rotate_priority(rreg.rr_priority);
        end else if (v_sel_avst.sop == 1'b1) begin
          v_int.inpacket[v_int.channel] = 1'b1;
        end
      end
    end

    if (reset_i)
      v_int = sig_init();

    rcmb = v_int;
  end

  assign src_sop_o     = rreg.avst.sop;
  assign src_eop_o     = rreg.avst.eop;
  assign src_valid_o   = rreg.avst.valid;
  assign src_data_o    = rreg.avst.data;
  assign src_empty_o   = rreg.avst.empty;
  assign src_channel_o = c_CH_W'(rreg.channel);

endmodule
// verilator lint_on MULTITOP
