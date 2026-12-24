// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Structural model. Edit this file before the matching SystemVerilog module.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

package Colibri_Proto_Aurora_64b66b_Optimized_aurora_opt_rx {
    private import ScalarValues::*;
    private import ArchitectureMeta::*;

    @ArtifactTrace {
        rtlPath = "src/proto/aurora_64b66b/optimized/aurora_opt_rx.sv";
    }
    part def aurora_opt_rx {
        doc /* Structural contract for the SystemVerilog module. RTL follows this part. */
        attribute g_N_LANES : Integer = 1;
        attribute g_LANE_WIDTH : Integer = 32;
        attribute g_GBX_BUF_SIZE : String = "colibri_aurora_const::c_AURORA_ENC_WIDTH * 16";
        attribute g_DISABLE_DESCRAMBLER : Boolean = false;
        attribute g_SH_INVALID_CNT_MAX : Integer = 16;
        attribute g_ELASTIC_FIFO : Boolean = false;

        in item snk_clk_i;
        in item src_clk_i;
        in item ram_clk_i;
        in item src_reset_i;
        in item snk_valid_i;
        attribute snk_valid_i_sv : String = "logic [g_N_LANES-1:0] snk_valid_i";
        out item src_sop_o;
        out item src_eop_o;
        out item src_valid_o;
        out item src_error_o;
        out item src_data_o;
        attribute src_data_o_sv : String = "logic [colibri_aurora_const::c_AURORA_DATA_WIDTH-1:0] src_data_o";
        out item src_empty_o;
        attribute src_empty_o_sv : String = "logic [colibri_utils::log2ceil(colibri_aurora_const::c_AURORA_DATA_WIDTH / 8)-1:0] src_empty_o";
        out item src_link_up_o;
    }

    part auroraOptRxUse : aurora_opt_rx;
}
