# SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
#
# Ancillary repository file (not Covered Source). RTL is under CERN-OHL-W; see NOTICE.
# Minimal cocotb example for pulse_stretcher (Verilator backend).

SIM ?= verilator
TOPLEVEL_LANG = verilog

PWD := $(shell pwd)
ROOT := $(abspath $(PWD)/../..)

VERILOG_SOURCES = \
	$(ROOT)/src/common/utils.sv \
	$(ROOT)/src/common/pulse_stretcher.sv

TOPLEVEL = pulse_stretcher
COCOTB_TEST_MODULES = test_pulse_stretcher

COMPILE_ARGS += -Wno-DECLFILENAME -Wno-MULTITOP -Gg_LENGTH=3

include $(shell cocotb-config --makefiles)/Makefile.sim
