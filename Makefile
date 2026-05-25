# =============================================================================
# File         : Makefile
# Description  : Master Makefile — Stopwatch RTL → GDSII
# =============================================================================

DESIGN     := stopwatch_top
RTL_FILES  := rtl/stopwatch_sub.v rtl/stopwatch_top.v
TB_FILE    := tb/stopwatch_tb.v

# Tools — override with your installation paths
IVERILOG   := iverilog
VVP        := vvp
DC         := dc_shell-xg-t
INNOVUS    := innovus
PT         := pt_shell
CALIBRE    := calibre

.PHONY: all sim synth fp pnr sta drc lvs clean help

# Default target
all: help

# ---------------------------------------------------------------------------
# SIMULATION (Icarus Verilog)
# ---------------------------------------------------------------------------
sim:
	@echo ">>> Compiling and simulating (fast mode) <<<"
	$(IVERILOG) -DFAST_SIM -g2012 -o tb/sim.out \
	    $(RTL_FILES) $(TB_FILE)
	$(VVP) tb/sim.out
	@echo ">>> Check tb/stopwatch_tb.vcd for waveforms <<<"

sim_full:
	@echo ">>> Full timing simulation (slow — uses real 50 MHz counts) <<<"
	$(IVERILOG) -g2012 -o tb/sim_full.out $(RTL_FILES) $(TB_FILE)
	$(VVP) tb/sim_full.out

# ---------------------------------------------------------------------------
# SYNTHESIS (Design Compiler)
# ---------------------------------------------------------------------------
synth:
	@echo ">>> Running DC Synthesis <<<"
	mkdir -p synth/reports synth/outputs
	cd synth && $(DC) -f synth_dc.tcl | tee reports/dc_run.log

synth_yosys:
	@echo ">>> Running Yosys Synthesis (open source) <<<"
	mkdir -p synth/reports synth/outputs
	cd synth && yosys synth_yosys.ys | tee reports/yosys_run.log

# ---------------------------------------------------------------------------
# FLOORPLAN
# ---------------------------------------------------------------------------
fp:
	@echo ">>> Running Floorplan <<<"
	mkdir -p pnr/reports pnr/outputs
	cd pnr && $(INNOVUS) -init floorplan.tcl \
	    -log reports/fp.log -overwrite

# ---------------------------------------------------------------------------
# PLACE & ROUTE
# ---------------------------------------------------------------------------
pnr:
	@echo ">>> Running Place and Route <<<"
	mkdir -p pnr/reports pnr/outputs
	cd pnr && $(INNOVUS) -init pnr_run.tcl \
	    -log reports/pnr.log -overwrite

# ---------------------------------------------------------------------------
# STATIC TIMING ANALYSIS
# ---------------------------------------------------------------------------
sta:
	@echo ">>> Running PrimeTime STA <<<"
	mkdir -p sta/reports
	cd sta && $(PT) -f sta.tcl | tee reports/sta.log

# ---------------------------------------------------------------------------
# DRC / LVS
# ---------------------------------------------------------------------------
drc lvs:
	@echo ">>> Running Calibre DRC/LVS <<<"
	bash scripts/run_drc_lvs.sh

# ---------------------------------------------------------------------------
# CLEAN
# ---------------------------------------------------------------------------
clean:
	rm -f tb/sim.out tb/sim_full.out tb/stopwatch_tb.vcd
	rm -rf synth/outputs synth/reports synth/WORK
	rm -rf pnr/outputs pnr/reports
	rm -rf sta/reports
	rm -rf reports/calibre

# ---------------------------------------------------------------------------
# HELP
# ---------------------------------------------------------------------------
help:
	@echo ""
	@echo "  Stopwatch Physical Design Flow"
	@echo "  ==============================="
	@echo "  make sim        — RTL simulation (Icarus, fast)"
	@echo "  make sim_full   — RTL simulation (real timing)"
	@echo "  make synth      — Logic synthesis (DC Compiler)"
	@echo "  make synth_yosys— Logic synthesis (Yosys, OSS)"
	@echo "  make fp         — Floorplan (Innovus)"
	@echo "  make pnr        — Place & Route (Innovus)"
	@echo "  make sta        — Sign-off STA (PrimeTime)"
	@echo "  make drc        — DRC/LVS (Calibre)"
	@echo "  make clean      — Remove all generated files"
	@echo ""
