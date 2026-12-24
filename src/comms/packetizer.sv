// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Modified: 2026-12-24, Kari Vierimaa, Kempele, Finland.
// Translated from VHDL to SystemVerilog.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

// Stream Packetizer.
// Converts a continuous stream to an Avalon-ST packeted stream.
// Deviation from VHDL: VHDL-2008 generic function `g_header_detect_func` is
// replaced by the combinational input port `snk_header_match_i` evaluated on
// `snk_data_i` by the caller (synthesizable in both Verilator and Yosys).

`timescale 1ns/1ps

module packetizer #(
  parameter int g_INPUT_WIDTH      = 8,
  parameter int g_OUTPUT_WIDTH     = g_INPUT_WIDTH,
  parameter int g_MAX_PACKET_BYTES = 64,
  localparam int c_SIZE_W  = colibri_utils::log2ceil(g_MAX_PACKET_BYTES) + 1,
  localparam int c_EMPTY_W = colibri_types::avst_empty_width(g_OUTPUT_WIDTH, 8)
) (
  input  logic                      clk_i,
  input  logic                      reset_i,
  input  logic [c_SIZE_W-1:0]       pkt_size_i,
  input  logic [g_INPUT_WIDTH-1:0]  snk_data_i,
  input  logic                      snk_valid_i,
  input  logic                      snk_header_match_i,
  output logic                      src_sop_o,
  output logic                      src_eop_o,
  output logic                      src_valid_o,
  output logic                      src_error_o,
  output logic [g_OUTPUT_WIDTH-1:0] src_data_o,
  output logic [c_EMPTY_W-1:0]      src_empty_o
);

  localparam int c_GBX_RATIO   = g_OUTPUT_WIDTH / g_INPUT_WIDTH;
  localparam int c_FRAME_BYTES = g_OUTPUT_WIDTH / 8;
  localparam int c_MAX_FRAMES  = colibri_utils::div_ceil(g_MAX_PACKET_BYTES, c_FRAME_BYTES);

  if ((g_OUTPUT_WIDTH % g_INPUT_WIDTH) != 0) begin : gen_ratio_check
    $error("ERROR: g_OUTPUT_WIDTH must be multiple of g_INPUT_WIDTH");
  end
  if ((g_OUTPUT_WIDTH % 8) != 0) begin : gen_align_check
    $error("ERROR: g_OUTPUT_WIDTH must be byte-aligned.");
  end

  typedef enum logic {
    S_HEADER = 1'b0,
    S_DATA   = 1'b1
  } fsm_t;

  typedef struct packed {
    fsm_t                              state;
    logic [31:0]                       frame;
    logic [31:0]                       size;
    logic [31:0]                       count;
    logic                              sop;
    logic                              eop;
    logic                              err;
    logic [31:0]                       empty;
    logic [c_GBX_RATIO*g_INPUT_WIDTH-1:0] data;
    logic                              valid;
  } sig_t;

  sig_t rreg;
  sig_t rcmb;

  initial rreg = '0;

  always_ff @(posedge clk_i) begin : proc_reg
    rreg <= rcmb;
  end

  always_comb begin : proc_fsm
    sig_t v_int;
    v_int       = rreg;
    v_int.valid = 1'b0;

    if (rreg.valid) begin
      v_int.sop   = 1'b0;
      v_int.eop   = 1'b0;
      v_int.err   = 1'b0;
      v_int.empty = '0;
      v_int.data  = '0;
    end

    case (rreg.state)
      S_HEADER: begin
        v_int.count = '0;
        v_int.frame = '0;
        if (snk_valid_i && snk_header_match_i) begin
          // Element 0 is packed into the MSBs, matching slv_array_to_slv.
          v_int.data[(c_GBX_RATIO - 1)*g_INPUT_WIDTH +: g_INPUT_WIDTH] = snk_data_i;
          if ((int'(pkt_size_i) > c_FRAME_BYTES) || (int'(pkt_size_i) == 0)) begin
            v_int.state = S_DATA;
            v_int.size  = 32'(pkt_size_i);
            v_int.sop   = 1'b1;
            v_int.eop   = 1'b0;
            if (c_GBX_RATIO == 1) begin
              v_int.frame = 32'(1);
              v_int.valid = 1'b1;
            end else begin
              v_int.count = rreg.count + 32'(1);
            end
          end else begin
            v_int.sop   = 1'b1;
            v_int.eop   = 1'b1;
            v_int.err   = 1'b1;
            v_int.valid = 1'b1;
          end
        end
      end

      S_DATA: begin
        if (snk_valid_i) begin
          for (int k = 0; k < c_GBX_RATIO; k++) begin
            if (rreg.count == 32'(k))
              v_int.data[(c_GBX_RATIO - 1 - k)*g_INPUT_WIDTH +: g_INPUT_WIDTH] = snk_data_i;
          end
          if (rreg.count == 32'(c_GBX_RATIO - 1)) begin
            v_int.count = '0;
            v_int.valid = 1'b1;
            if ((((int'(rreg.frame) + 1) * c_FRAME_BYTES) < int'(rreg.size)) || (rreg.size == '0)) begin
              v_int.frame = rreg.frame + 32'(1);
              v_int.eop   = 1'b0;
              if (int'(rreg.frame) == (c_MAX_FRAMES - 1)) begin
                v_int.eop   = 1'b1;
                v_int.state = S_HEADER;
              end
            end else begin
              v_int.empty = 32'((int'(rreg.frame) + 1) * c_FRAME_BYTES - int'(rreg.size));
              v_int.eop   = 1'b1;
              v_int.state = S_HEADER;
            end
          end else begin
            v_int.count = rreg.count + 32'(1);
          end
        end
      end

      default: v_int = '0;
    endcase

    if (reset_i)
      v_int = '0;

    rcmb = v_int;
  end

  assign src_data_o  = rreg.data;
  assign src_valid_o = rreg.valid;
  assign src_sop_o   = rreg.sop;
  assign src_eop_o   = rreg.eop;
  assign src_empty_o = c_EMPTY_W'(rreg.empty);
  assign src_error_o = rreg.err;

endmodule
