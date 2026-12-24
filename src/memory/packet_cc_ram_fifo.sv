// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Modified: 2026-12-24, Kari Vierimaa, Kempele, Finland.
// Translated from VHDL to SystemVerilog.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

// Packet FIFO in a simple dual-port RAM, with a latency fifo, size cc_fifo,
// and free-space cc_fifo (upstream v0.2).

`timescale 1ns/1ps

module packet_cc_ram_fifo #(
  parameter int g_DATA_WIDTH       = 32,
  parameter int g_MAX_PACKET_BYTES = 256,
  parameter int g_NUM_PACKETS      = 4,
  parameter int g_SNK_DATA_WIDTH   = g_DATA_WIDTH,
  parameter int g_SRC_DATA_WIDTH   = g_DATA_WIDTH,
  parameter colibri_utils::compiler_t g_IMPL_STYLE = colibri_utils::get_compiler()
) (
  input  logic reset_i,
  input  logic snk_clk_i,
  input  logic src_clk_i,
  input  logic snk_sop_i,
  input  logic snk_eop_i,
  input  logic [g_SNK_DATA_WIDTH-1:0] snk_data_i,
  input  logic [colibri_utils::downto_width(colibri_utils::log2ceil(g_SNK_DATA_WIDTH / 8))-1:0] snk_empty_i,
  input  logic snk_valid_i,
  output logic snk_ready_o,
  input  logic snk_drop_i,
  output logic src_sop_o,
  output logic src_eop_o,
  output logic [g_SRC_DATA_WIDTH-1:0] src_data_o,
  output logic [colibri_utils::downto_width(colibri_utils::log2ceil(g_SRC_DATA_WIDTH / 8))-1:0] src_empty_o,
  output logic [colibri_utils::downto_width(colibri_utils::log2ceil(g_MAX_PACKET_BYTES * g_NUM_PACKETS + 1))-1:0] src_size_o,
  input  logic src_ready_i,
  output logic src_valid_o
);

  localparam int c_LAT_FIFO_WORDS = 4;
  localparam int c_MAX_WIDTH      = colibri_utils::maximum(g_SNK_DATA_WIDTH, g_SRC_DATA_WIDTH);
  localparam int c_RATIO          = c_MAX_WIDTH / colibri_utils::minimum(g_SNK_DATA_WIDTH, g_SRC_DATA_WIDTH);
  localparam int c_MAX_BYTES      = c_MAX_WIDTH / 8;
  localparam int c_NUM_WORDS      = g_MAX_PACKET_BYTES * g_NUM_PACKETS / c_MAX_BYTES;
  localparam int c_SNK_PER_WORD   = c_MAX_WIDTH / g_SNK_DATA_WIDTH;
  localparam int c_SRC_PER_WORD   = c_MAX_WIDTH / g_SRC_DATA_WIDTH;
  localparam int c_SNK_WORDS      = c_NUM_WORDS * c_SNK_PER_WORD;
  localparam int c_SRC_WORDS      = c_NUM_WORDS * c_SRC_PER_WORD;
  localparam bit c_ALIGN_WR       = (c_RATIO > 1) && (g_SRC_DATA_WIDTH > g_SNK_DATA_WIDTH);
  localparam bit c_ALIGN_RD       = (c_RATIO > 1) && (g_SNK_DATA_WIDTH > g_SRC_DATA_WIDTH);
  localparam int c_SNK_EMPTY_W    = colibri_types::avst_empty_width(g_SNK_DATA_WIDTH, 8);
  localparam int c_SRC_EMPTY_W    = colibri_types::avst_empty_width(g_SRC_DATA_WIDTH, 8);
  localparam int c_SIZE_W         = colibri_utils::downto_width(
    colibri_utils::log2ceil(g_MAX_PACKET_BYTES * g_NUM_PACKETS + 1)
  );
  localparam int c_FREE_W         = colibri_utils::downto_width(
    colibri_utils::log2ceil(c_NUM_WORDS + 1)
  );
  localparam int c_SNK_AW         = colibri_utils::downto_width(colibri_utils::log2ceil(c_SNK_WORDS));
  localparam int c_SRC_AW         = colibri_utils::downto_width(colibri_utils::log2ceil(c_SRC_WORDS));
  localparam int c_PKT_PTR_W      = colibri_utils::downto_width(colibri_utils::log2ceil(g_NUM_PACKETS));
  localparam int c_PIPE_USED_W    = colibri_utils::log2ceil(c_LAT_FIFO_WORDS) + 1;
  localparam int c_KEEP_W         = g_SNK_DATA_WIDTH / 8;

  function automatic int eop_snk_addr(input int addr);
    if (!c_ALIGN_WR)
      return colibri_utils::advance(addr, c_SNK_WORDS - 1);
    else if (addr < (c_SNK_WORDS - c_RATIO))
      return c_RATIO * ((addr / c_RATIO) + 1);
    return 0;
  endfunction

  function automatic int eop_snk_pad(input int addr);
    if (!c_ALIGN_WR)
      return 0;
    return c_RATIO * ((addr / c_RATIO) + 1) - (addr + 1);
  endfunction

  function automatic int start_src_addr(input int addr);
    if (!c_ALIGN_RD)
      return addr;
    else if (addr <= (c_SRC_WORDS - c_RATIO))
      return c_RATIO * colibri_utils::div_ceil(addr, c_RATIO);
    return 0;
  endfunction

  `COLIBRI_AVST_MASTER_T(avst_snk_t, g_SNK_DATA_WIDTH, c_SNK_EMPTY_W);
  `COLIBRI_AVST_MASTER_T(avst_src_t, g_SRC_DATA_WIDTH, c_SRC_EMPTY_W);

  typedef enum logic [1:0] {
    S_IDLE   = 2'd0,
    S_PACKET = 2'd1,
    S_SIZE   = 2'd2,
    S_DROP   = 2'd3
  } snk_fsm_t;

  typedef enum logic {
    SRC_IDLE   = 1'b0,
    SRC_PACKET = 1'b1
  } src_fsm_t;

  typedef struct {
    snk_fsm_t state;
    logic ready;
    int level;
    int size;
    int addr;
    int start;
    logic size_write;
  } snk_sig_t;

  typedef struct {
    src_fsm_t state;
    logic rdram;
    logic rdpipe;
    logic rdsize;
    int size;
    int empty;
    int words;
    int rdcnt;
    int outcnt;
    int addr;
    avst_src_t avst;
  } src_sig_t;

  localparam avst_src_t c_AVST_INIT = `COLIBRI_AVST_MASTER_INIT;

  logic reset_snk;
  logic reset_src;

  avst_snk_t skid;
  logic [g_SNK_DATA_WIDTH-1:0] skid_data;
  logic [c_SNK_EMPTY_W-1:0] skid_empty;
  logic skid_sop;
  logic skid_eop;
  logic skid_valid;
  logic skid_drop;
  logic [0:0] drop_in;
  logic [0:0] drop_out;

  logic ram_wren;
  logic ram_rden;
  logic [c_SNK_AW-1:0] ram_wraddr;
  logic [c_SRC_AW-1:0] ram_rdaddr;
  logic [g_SNK_DATA_WIDTH-1:0] ram_wrdata;
  logic [g_SRC_DATA_WIDTH-1:0] ram_rddata;

  logic rdram_reg;
  logic [g_SRC_DATA_WIDTH-1:0] pipe_data;
  logic pipe_empty;
  logic [c_PIPE_USED_W-1:0] pipe_usedw;

  logic size_wrreq;
  logic size_rdreq;
  logic size_rdempty;
  logic size_wrfull;
  logic [c_PKT_PTR_W-1:0] size_wrusedw;
  logic [c_SIZE_W-1:0] size_data;
  logic [c_SIZE_W-1:0] size_q;
  logic size_almost_full;

  logic free_wrreq;
  logic free_rdreq;
  logic free_rdempty;
  logic [c_FREE_W-1:0] free_data;
  logic [c_FREE_W-1:0] free_q;

  snk_sig_t snk_rreg;
  snk_sig_t snk_rcmb;
  src_sig_t src_rreg;
  src_sig_t src_rcmb;

  assign skid.data  = skid_data;
  assign skid.empty = skid_empty;
  assign skid.sop   = skid_sop;
  assign skid.eop   = skid_eop;
  assign skid.valid = skid_valid;
  assign drop_in    = snk_drop_i;
  assign skid_drop  = drop_out;

  assign size_almost_full = (int'(size_wrusedw) < (g_NUM_PACKETS - 2)) ? 1'b0 : 1'b1;

  initial begin
    snk_rreg.state      = S_IDLE;
    snk_rreg.ready      = 1'b0;
    snk_rreg.level      = 0;
    snk_rreg.size       = 0;
    snk_rreg.addr       = 0;
    snk_rreg.start      = 0;
    snk_rreg.size_write = 1'b0;
    src_rreg.state  = SRC_IDLE;
    src_rreg.rdram  = 1'b0;
    src_rreg.rdpipe = 1'b0;
    src_rreg.rdsize = 1'b0;
    src_rreg.size   = 0;
    src_rreg.empty  = 0;
    src_rreg.words  = 0;
    src_rreg.rdcnt  = 0;
    src_rreg.outcnt = 0;
    src_rreg.addr   = 0;
    src_rreg.avst   = c_AVST_INIT;
  end

  synchro_reset snk_reset_inst (
    .clk_i(snk_clk_i),
    .reset_i(reset_i),
    .reset_o(reset_snk)
  );

  synchro_reset src_reset_inst (
    .clk_i(src_clk_i),
    .reset_i(reset_i),
    .reset_o(reset_src)
  );

  // verilator lint_off PINMISSING
  skid_buffer #(
    .g_DATA_WIDTH(g_SNK_DATA_WIDTH)
  ) skid_buffer_inst (
    .clk_i(snk_clk_i),
    .reset_i(reset_snk),
    .snk_data_i(snk_data_i),
    .snk_empty_i(snk_empty_i),
    .snk_keep_i({c_KEEP_W{1'b0}}),
    .snk_sop_i(snk_sop_i),
    .snk_eop_i(snk_eop_i),
    .snk_valid_i(snk_valid_i),
    .snk_ready_o(snk_ready_o),
    .src_data_o(skid_data),
    .src_empty_o(skid_empty),
    .src_sop_o(skid_sop),
    .src_eop_o(skid_eop),
    .src_valid_o(skid_valid),
    .src_ready_i(snk_rcmb.ready)
  );

  stream_buffer #(
    .g_DATA_WIDTH(1),
    .g_REGISTER_DATAPATH(1'b0)
  ) drop_buf_inst (
    .reset_i(reset_snk),
    .clk_i(snk_clk_i),
    .snk_data_i(drop_in),
    .snk_valid_i(snk_valid_i),
    .src_data_o(drop_out),
    .src_ready_i(snk_rcmb.ready)
  );
  // verilator lint_on PINMISSING

  simple_dpram #(
    .g_A_DATA_WIDTH(g_SNK_DATA_WIDTH),
    .g_B_DATA_WIDTH(g_SRC_DATA_WIDTH),
    .g_N_WORDS(c_NUM_WORDS),
    .g_A_ADDR_WIDTH(c_SNK_AW),
    .g_B_ADDR_WIDTH(c_SRC_AW),
    .g_REGISTER_OUT(1'b1),
    .g_IMPL_STYLE(g_IMPL_STYLE)
  ) main_ram_inst (
    .wrclk_i(snk_clk_i),
    .wren_i(ram_wren),
    .wraddr_i(ram_wraddr),
    .wrdata_i(ram_wrdata),
    .rdclk_i(src_clk_i),
    .rden_i(ram_rden),
    .rdaddr_i(ram_rdaddr),
    .rddata_o(ram_rddata)
  );

  always_ff @(posedge src_clk_i) begin : proc_rdram_reg
    rdram_reg <= src_rreg.rdram;
  end

  // verilator lint_off PINCONNECTEMPTY
  fifo #(
    .g_NUM_WORDS(c_LAT_FIFO_WORDS),
    .g_INPUT_WIDTH(g_SRC_DATA_WIDTH),
    .g_ENABLE_FWFT(1'b1)
  ) latency_fifo_inst (
    .clk_i(src_clk_i),
    .reset_i(reset_src),
    .data_i(ram_rddata),
    .wrreq_i(rdram_reg),
    .rdreq_i(src_rcmb.rdpipe),
    .q_o(pipe_data),
    .usedw_o(pipe_usedw),
    .empty_o(pipe_empty),
    .full_o()
  );

  cc_fifo #(
    .g_NUM_WORDS(g_NUM_PACKETS),
    .g_INPUT_WIDTH(c_SIZE_W),
    .g_ENABLE_FWFT(1'b1)
  ) size_fifo_inst (
    .reset_i(reset_i),
    .wrclk_i(snk_clk_i),
    .rdclk_i(src_clk_i),
    .data_i(size_data),
    .wrreq_i(size_wrreq),
    .rdreq_i(size_rdreq),
    .q_o(size_q),
    .wrusedw_o(size_wrusedw),
    .rdusedw_o(),
    .wrempty_o(),
    .wrfull_o(size_wrfull),
    .rdempty_o(size_rdempty),
    .rdfull_o(),
    .wrq_o(),
    .wrq_valid_o()
  );

  cc_fifo #(
    .g_NUM_WORDS(2 * g_NUM_PACKETS),
    .g_INPUT_WIDTH(c_FREE_W),
    .g_ENABLE_FWFT(1'b1)
  ) free_fifo_inst (
    .reset_i(reset_i),
    .wrclk_i(src_clk_i),
    .rdclk_i(snk_clk_i),
    .data_i(free_data),
    .wrreq_i(free_wrreq),
    .rdreq_i(free_rdreq),
    .q_o(free_q),
    .wrusedw_o(),
    .rdusedw_o(),
    .wrempty_o(),
    .wrfull_o(),
    .rdempty_o(free_rdempty),
    .rdfull_o(),
    .wrq_o(),
    .wrq_valid_o()
  );
  // verilator lint_on PINCONNECTEMPTY

  always_ff @(posedge snk_clk_i) begin : proc_snk_reg
    snk_rreg <= snk_rcmb;
  end

  always_comb begin : proc_write_fsm
    snk_sig_t v_int;
    v_int            = snk_rreg;
    v_int.ready      = 1'b0;
    v_int.size_write = 1'b0;

    if (!free_rdempty) begin
      if (snk_rreg.level >= (int'(free_q) * c_SNK_PER_WORD))
        v_int.level = snk_rreg.level - (int'(free_q) * c_SNK_PER_WORD);
      else
        v_int.level = 0;
    end

    case (snk_rreg.state)
      S_IDLE: begin
        if (snk_rreg.level != c_SNK_WORDS) begin
          if (skid.valid && skid.sop && !skid_drop) begin
            v_int.ready = 1'b1;
            v_int.start = snk_rreg.addr;
            v_int.addr  = colibri_utils::advance(snk_rreg.addr, c_SNK_WORDS - 1);
            v_int.level = v_int.level + 1;
            if (!skid.eop) begin
              v_int.size  = g_SNK_DATA_WIDTH / 8;
              v_int.state = S_PACKET;
            end else begin
              v_int.size  = (g_SNK_DATA_WIDTH / 8) - int'(skid.empty);
              v_int.addr  = eop_snk_addr(snk_rreg.addr);
              v_int.level = v_int.level + eop_snk_pad(snk_rreg.addr);
              if (!size_almost_full)
                v_int.size_write = 1'b1;
              else
                v_int.state = S_SIZE;
            end
          end else if (skid.valid) begin
            v_int.ready = 1'b1;
            if (!skid.eop)
              v_int.state = S_DROP;
          end
        end
      end

      S_PACKET: begin
        if (snk_rreg.level != c_SNK_WORDS) begin
          if (skid_drop || snk_drop_i) begin
            v_int.addr  = snk_rreg.start;
            v_int.level = v_int.level - (snk_rreg.size * 8) / g_SNK_DATA_WIDTH;
            v_int.ready = 1'b1;
            if (skid.eop)
              v_int.state = S_IDLE;
            else
              v_int.state = S_DROP;
          end else if (skid.valid) begin
            v_int.ready = 1'b1;
            v_int.addr  = colibri_utils::advance(snk_rreg.addr, c_SNK_WORDS - 1);
            v_int.level = v_int.level + 1;
            if (!skid.eop) begin
              v_int.size  = snk_rreg.size + (g_SNK_DATA_WIDTH / 8);
              v_int.state = S_PACKET;
            end else begin
              v_int.size  = snk_rreg.size + (g_SNK_DATA_WIDTH / 8) - int'(skid.empty);
              v_int.addr  = eop_snk_addr(snk_rreg.addr);
              v_int.level = v_int.level + eop_snk_pad(snk_rreg.addr);
              if (!size_wrfull) begin
                v_int.size_write = 1'b1;
                v_int.state      = S_IDLE;
              end else begin
                v_int.state = S_SIZE;
              end
            end
          end
        end else begin
          // Single packet too big for storage (DROP).
          if ((snk_rreg.size / (g_SNK_DATA_WIDTH / 8)) == snk_rreg.level) begin
            v_int.addr  = snk_rreg.start;
            v_int.level = v_int.level - (snk_rreg.size * 8) / g_SNK_DATA_WIDTH;
            if (skid.eop)
              v_int.state = S_IDLE;
            else
              v_int.state = S_DROP;
          end
        end
      end

      S_SIZE: begin
        if (!size_wrfull) begin
          v_int.size_write = 1'b1;
          v_int.state      = S_IDLE;
        end
      end

      S_DROP: begin
        v_int.ready = 1'b1;
        if (skid.valid && skid.eop)
          v_int.state = S_IDLE;
      end

      default: begin
      end
    endcase

    if (reset_i) begin
      v_int.state      = S_IDLE;
      v_int.ready      = 1'b0;
      v_int.level      = 0;
      v_int.size       = 0;
      v_int.addr       = 0;
      v_int.start      = 0;
      v_int.size_write = 1'b0;
    end

    snk_rcmb = v_int;
  end

  assign ram_wren   = skid.valid & snk_rcmb.ready;
  assign ram_wraddr = c_SNK_AW'(snk_rreg.addr);
  assign ram_wrdata = skid.data;
  assign size_wrreq = snk_rreg.size_write;
  assign size_data  = c_SIZE_W'(snk_rreg.size);

  always_comb begin : proc_read_fsm
    src_sig_t v_int;
    v_int        = src_rreg;
    v_int.rdsize = 1'b0;
    v_int.rdram  = 1'b0;
    v_int.rdpipe = 1'b0;

    if (src_ready_i)
      v_int.avst = c_AVST_INIT;

    case (src_rreg.state)
      SRC_IDLE: begin
        if (!size_rdempty && !v_int.avst.valid) begin
          v_int.size   = int'(size_q);
          v_int.words  = int'(colibri_utils::uval#(c_SIZE_W)::div_ceil(size_q, g_SRC_DATA_WIDTH / 8));
          v_int.rdcnt  = 0;
          v_int.outcnt = 0;
          v_int.addr   = start_src_addr(src_rreg.addr);
          v_int.empty  = (g_SRC_DATA_WIDTH / 8) * v_int.words - v_int.size;
          v_int.state  = SRC_PACKET;
        end
      end

      SRC_PACKET: begin
        if (int'(pipe_usedw) < (c_LAT_FIFO_WORDS / 2)) begin
          if (src_rreg.rdcnt < src_rreg.words) begin
            v_int.rdram = 1'b1;
            v_int.addr  = colibri_utils::advance(src_rreg.addr, c_SRC_WORDS - 1);
            v_int.rdcnt = src_rreg.rdcnt + 1;
            if (src_rreg.rdcnt == (src_rreg.words - 1))
              v_int.rdsize = 1'b1;
          end
        end

        if (!v_int.avst.valid && !pipe_empty) begin
          v_int.avst = c_AVST_INIT;
          if (src_rreg.outcnt == 0)
            v_int.avst.sop = 1'b1;
          v_int.rdpipe     = 1'b1;
          v_int.avst.valid = 1'b1;
          v_int.avst.data  = pipe_data;
          v_int.outcnt     = src_rreg.outcnt + 1;
          if (src_rreg.outcnt == (src_rreg.words - 1)) begin
            v_int.avst.eop   = 1'b1;
            v_int.avst.empty = c_SRC_EMPTY_W'(v_int.empty);
            v_int.state      = SRC_IDLE;
          end
        end
      end

      default: begin
      end
    endcase

    if (reset_src) begin
      v_int.state  = SRC_IDLE;
      v_int.rdram  = 1'b0;
      v_int.rdpipe = 1'b0;
      v_int.rdsize = 1'b0;
      v_int.size   = 0;
      v_int.empty  = 0;
      v_int.words  = 0;
      v_int.rdcnt  = 0;
      v_int.outcnt = 0;
      v_int.addr   = 0;
      v_int.avst   = c_AVST_INIT;
    end

    src_rcmb = v_int;
  end

  always_ff @(posedge src_clk_i) begin : proc_src_reg
    src_rreg <= src_rcmb;
  end

  assign ram_rdaddr  = c_SRC_AW'(src_rreg.addr);
  assign ram_rden    = src_rcmb.rdram;
  assign size_rdreq  = src_rreg.rdsize;
  assign free_wrreq  = src_rreg.rdsize;
  assign free_data   = c_FREE_W'(colibri_utils::div_ceil(src_rreg.size, c_MAX_BYTES));
  assign free_rdreq  = ~free_rdempty;
  assign src_sop_o   = src_rreg.avst.sop;
  assign src_eop_o   = src_rreg.avst.eop;
  assign src_data_o  = src_rreg.avst.data;
  assign src_empty_o = src_rreg.avst.empty;
  assign src_size_o  = c_SIZE_W'(src_rreg.size);
  assign src_valid_o = src_rreg.avst.valid;

endmodule
