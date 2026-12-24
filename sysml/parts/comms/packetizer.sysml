// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Structural model. Edit this file before the matching SystemVerilog module.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

package Colibri_Comms_packetizer {
    private import ScalarValues::*;
    private import ArchitectureMeta::*;

    @ArtifactTrace {
        rtlPath = "src/comms/packetizer.sv";
        verifPath = "sim/comms/packetizer_tb.sv";
    }
    part def packetizer {
        doc /* Structural contract for the SystemVerilog module. RTL follows this part. */
        attribute g_INPUT_WIDTH : Integer = 8;
        attribute g_OUTPUT_WIDTH : String = "g_INPUT_WIDTH";
        attribute g_MAX_PACKET_BYTES : Integer = 64;

        in item clk_i;
        in item reset_i;
        in item pkt_size_i;
        attribute pkt_size_i_sv : String = "logic [c_SIZE_W-1:0] pkt_size_i";
        in item snk_data_i;
        attribute snk_data_i_sv : String = "logic [g_INPUT_WIDTH-1:0] snk_data_i";
        in item snk_valid_i;
        in item snk_header_match_i;
        out item src_sop_o;
        out item src_eop_o;
        out item src_valid_o;
        out item src_error_o;
        out item src_data_o;
        attribute src_data_o_sv : String = "logic [g_OUTPUT_WIDTH-1:0] src_data_o";
        out item src_empty_o;
        attribute src_empty_o_sv : String = "logic [c_EMPTY_W-1:0] src_empty_o";
    }

    part packetizerUse : packetizer;
}
