// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Structural model. Edit this file before the matching SystemVerilog module.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

package Colibri_Proto_Aurora_64b66b_Optimized_channel_bond_opt {
    private import ScalarValues::*;
    private import ArchitectureMeta::*;

    @ArtifactTrace {
        rtlPath = "src/proto/aurora_64b66b/optimized/channel_bond_opt.sv";
    }
    part def channel_bond_opt {
        doc /* Structural contract for the SystemVerilog module. RTL follows this part. */
        attribute g_N_LANES : Integer = 1;
        attribute g_BUF_SIZE : Integer = 8;
        attribute g_REGISTER_OUT : Boolean = true;

        in item clk_i;
        in item clk_ram_i;
        in item reset_i;
        in item snk_valid_i;
        attribute snk_valid_i_sv : String = "logic [g_N_LANES-1:0] snk_valid_i";
        out item src_valid_o;
        attribute src_valid_o_sv : String = "logic [g_N_LANES-1:0] src_valid_o";
        out item src_bond_o;
    }

    part channelBondOptUse : channel_bond_opt;
}
