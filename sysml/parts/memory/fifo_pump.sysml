// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Structural model. Edit this file before the matching SystemVerilog module.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

package Colibri_Memory_fifo_pump {
    private import ScalarValues::*;
    private import ArchitectureMeta::*;

    @ArtifactTrace {
        rtlPath = "src/memory/fifo_pump.sv";
        verifPath = "sim/memory/fifo_pump_tb.sv";
    }
    part def fifo_pump {
        doc /* Structural contract for the SystemVerilog module. RTL follows this part. */
        attribute g_NUM_WORDS : Integer = 4;
        attribute g_DATA_WIDTH : Integer = 32;
        attribute g_RAM_WIDTH : String = "g_DATA_WIDTH";
        attribute g_ENABLE_FWFT : Boolean = false;
        attribute g_USEDW_WIDTH : String = "colibri_utils::log2ceil(g_NUM_WORDS)";

        in item reset_i;
        in item clk_i;
        in item clk_ram_i;
        in item data_i;
        attribute data_i_sv : String = "logic [g_DATA_WIDTH-1:0] data_i";
        in item wrreq_i;
        in item rdreq_i;
        out item q_o;
        attribute q_o_sv : String = "logic [g_DATA_WIDTH-1:0] q_o";
        out item usedw_o;
        attribute usedw_o_sv : String = "logic [colibri_utils::downto_width(g_USEDW_WIDTH)-1:0] usedw_o";
        out item empty_o;
        out item full_o;
    }

    part fifoPumpUse : fifo_pump;
}
