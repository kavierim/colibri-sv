// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Structural model. Edit this file before the matching SystemVerilog module.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

package Colibri_Packet_packet_demux {
    private import ScalarValues::*;
    private import ArchitectureMeta::*;

    @ArtifactTrace {
        rtlPath = "src/packet/packet_demux.sv";
        verifPath = "sim/packet/packet_demux_tb.sv";
    }
    part def packet_demux {
        doc /* Structural contract for the SystemVerilog module. RTL follows this part. */
        attribute g_NUM_OUTPUTS : Integer = 3;
        attribute g_DATA_WIDTH : Integer = 32;
        attribute g_HEADER_WIDTH : Integer = 8;
        attribute g_REGISTER_DATAPATH : Boolean = false;

        in item clk_i;
        in item reset_i;
        in item snk_sop_i;
        in item snk_eop_i;
        in item snk_valid_i;
        out item snk_ready_o;
        in item snk_data_i;
        attribute snk_data_i_sv : String = "logic [g_DATA_WIDTH-1:0] snk_data_i";
        in item snk_empty_i;
        attribute snk_empty_i_sv : String = "logic [c_EMPTY_W-1:0] snk_empty_i";
        in item snk_header_i;
        attribute snk_header_i_sv : String = "logic [g_HEADER_WIDTH-1:0] snk_header_i";
        out item pipe_hdr_o;
        attribute pipe_hdr_o_sv : String = "logic [g_HEADER_WIDTH-1:0] pipe_hdr_o";
        in item sel_i;
        attribute sel_i_sv : String = "logic [c_SEL_W-1:0] sel_i";
        out item src_sop_o;
        attribute src_sop_o_sv : String = "logic [g_NUM_OUTPUTS-1:0] src_sop_o";
        out item src_eop_o;
        attribute src_eop_o_sv : String = "logic [g_NUM_OUTPUTS-1:0] src_eop_o";
        out item src_valid_o;
        attribute src_valid_o_sv : String = "logic [g_NUM_OUTPUTS-1:0] src_valid_o";
        in item src_ready_i;
        attribute src_ready_i_sv : String = "logic [g_NUM_OUTPUTS-1:0] src_ready_i";
        out item src_data_o;
        attribute src_data_o_sv : String = "logic [g_NUM_OUTPUTS*g_DATA_WIDTH-1:0] src_data_o";
        out item src_empty_o;
        attribute src_empty_o_sv : String = "logic [g_NUM_OUTPUTS*c_EMPTY_W-1:0] src_empty_o";
    }

    part packetDemuxUse : packet_demux;
}
