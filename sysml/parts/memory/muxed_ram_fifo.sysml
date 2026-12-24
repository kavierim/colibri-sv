// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Structural model. Edit this file before the matching SystemVerilog module.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

package Colibri_Memory_muxed_ram_fifo {
    private import ScalarValues::*;
    private import ArchitectureMeta::*;

    @ArtifactTrace {
        rtlPath = "src/memory/muxed_ram_fifo.sv";
        verifPath = "sim/memory/muxed_ram_fifo_tb.sv";
    }
    part def muxed_ram_fifo {
        doc /* Structural contract for the SystemVerilog module. RTL follows this part. */
        attribute g_NUM_WORDS : Integer = 8;
        attribute g_DATA_WIDTH : Integer = 16;
        attribute g_NUM_CHANNELS : Integer = 2;
        attribute g_ENABLE_FWFT : Boolean = false;
        attribute g_IMPL_STYLE : String = "colibri_utils::get_compiler()";

        in item clk_i;
        in item clk_ram_i;
        in item reset_i;
        in item data_i;
        attribute data_i_sv : String = "logic [g_NUM_CHANNELS*g_DATA_WIDTH-1:0] data_i";
        in item wrreq_i;
        attribute wrreq_i_sv : String = "logic [g_NUM_CHANNELS-1:0] wrreq_i";
        in item rdreq_i;
        attribute rdreq_i_sv : String = "logic [g_NUM_CHANNELS-1:0] rdreq_i";
        out item q_o;
        attribute q_o_sv : String = "logic [g_NUM_CHANNELS*g_DATA_WIDTH-1:0] q_o";
        out item usedw_o;
        attribute usedw_o_sv : String = "logic [g_NUM_CHANNELS*c_USEDW_W-1:0] usedw_o";
        out item empty_o;
        attribute empty_o_sv : String = "logic [g_NUM_CHANNELS-1:0] empty_o";
        out item full_o;
        attribute full_o_sv : String = "logic [g_NUM_CHANNELS-1:0] full_o";
    }

    part muxedRamFifoUse : muxed_ram_fifo;
}
