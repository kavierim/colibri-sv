# SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
# Minimal cocotb testbench for colibri-sv pulse_stretcher (g_LENGTH = 3).

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge


@cocotb.test()
async def test_pulse_stretch_and_retrigger(dut):
    """Single-cycle pulse stretches for g_LENGTH=3 cycles; retrigger extends it."""
    cocotb.start_soon(Clock(dut.clk_i, 10, unit="ns").start())

    dut.reset_i.value = 1
    dut.pulse_i.value = 0
    for _ in range(2):
        await RisingEdge(dut.clk_i)
    assert dut.pulse_o.value == 0, "pulse_o must be low during reset"

    dut.reset_i.value = 0
    await RisingEdge(dut.clk_i)

    # Emit one single-cycle input pulse and check 3 high cycles + return to 0.
    dut.pulse_i.value = 1
    await RisingEdge(dut.clk_i)
    dut.pulse_i.value = 0

    for cyc in range(3):
        await RisingEdge(dut.clk_i)
        assert dut.pulse_o.value == 1, f"expected high on stretched cycle {cyc}"

    await RisingEdge(dut.clk_i)
    assert dut.pulse_o.value == 0, "expected low after g_LENGTH cycles"

    # Retrigger on cycle 1 must hold pulse_o high for 3 additional cycles.
    dut.pulse_i.value = 1
    await RisingEdge(dut.clk_i)
    dut.pulse_i.value = 0
    await RisingEdge(dut.clk_i)
    assert dut.pulse_o.value == 1
    dut.pulse_i.value = 1
    await RisingEdge(dut.clk_i)
    dut.pulse_i.value = 0

    for cyc in range(3):
        await RisingEdge(dut.clk_i)
        assert dut.pulse_o.value == 1, f"expected high after retrigger cycle {cyc}"

    await RisingEdge(dut.clk_i)
    assert dut.pulse_o.value == 0, "expected low after retrigger expires"
