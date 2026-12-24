// SPDX-FileCopyrightText: 2026 CERN
// SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
// SPDX-License-Identifier: CERN-OHL-W-2.0
//
// Structural model. Edit this file before the matching SystemVerilog module.
// Upstream: https://gitlab.com/colibri-cern/colibri commit 9bbe453

package Colibri_Common_pulse_stretcher {
    private import ScalarValues::*;
    private import ArchitectureMeta::*;

    @ArtifactTrace {
        rtlPath = "src/common/pulse_stretcher.sv";
        verifPath = "sim/common/pulse_stretcher_tb.sv";
        fvPath = "fv/common/pulse_stretcher_sva.sv";
    }
    part def pulse_stretcher {
        doc /* Structural contract for the SystemVerilog module. RTL follows this part. */
        attribute g_LENGTH : Integer = 2;

        in item clk_i;
        in item reset_i;
        in item pulse_i;
        out item pulse_o;
    }

    part pulseStretcherUse : pulse_stretcher;
}
