# =============================================================================
# File         : floorplan.tcl
# Description  : Floorplan script for Stopwatch — Cadence Innovus
# Stage        : Init Design → Floorplan → Power Planning
# Usage        : innovus -init pnr/floorplan.tcl -log pnr/reports/fp.log
# =============================================================================

# =============================================================================
# 0. GLOBAL SETTINGS
# =============================================================================
set DESIGN_NAME  "stopwatch_top"
set NETLIST      "../synth/outputs/stopwatch_top_netlist.v"
set SDC_FILE     "../synth/outputs/stopwatch_top_post_synth.sdc"
set REPORT_DIR   "reports"
set OUTPUT_DIR   "outputs"

set LIB_PATH     "/pdk/28nm/std_cells/lef"
set TLEF         "$LIB_PATH/sc9_cln28hpm_base_rvt_tech.lef"
set CLEF         "$LIB_PATH/sc9_cln28hpm_base_rvt.lef"
set TIMING_LIB   "/pdk/28nm/std_cells/lib/sc9_cln28hpm_base_rvt_ss_0p81v_m40c.lib"
set CAPMODEL     "/pdk/28nm/rc_model/captable_28nm.capTbl"

file mkdir $REPORT_DIR
file mkdir $OUTPUT_DIR

# =============================================================================
# 1. INIT DESIGN
# =============================================================================
read_libs -lef [list $TLEF $CLEF]

read_netlist $NETLIST -top $DESIGN_NAME

init_design \
    -top_cell        $DESIGN_NAME \
    -lef_file        [list $TLEF $CLEF] \
    -lib_file        $TIMING_LIB \
    -rc_corner       typical \
    -cap_table       $CAPMODEL

read_timing_constraint $SDC_FILE

# =============================================================================
# 2. FLOORPLAN
#    Stopwatch is a small block:
#    Utilization = 65% (good for routing)
#    Aspect ratio = 1.0 (square die)
# =============================================================================
floorplan \
    -die_size_by_io_height  max \
    -site                   CoreSite \
    -utilization            0.65 \
    -aspect_ratio           1.0 \
    -core_margins_by_die    {5.0 5.0 5.0 5.0}

# Manual override — fixed die size (µm)
# floorplan -die_size {100 100 5 5 95 95}

# =============================================================================
# 3. IO PLACEMENT
#    Map BCD outputs to east / west, controls to north / south
# =============================================================================
set io_order_file "./io_order.tcl"  ;# see separate IO order file below
if {[file exists $io_order_file]} {
    source $io_order_file
}

# Or use auto-placement
place_io -random

# =============================================================================
# 4. POWER PLANNING
# =============================================================================
# Global power nets
global_net_connect  -net VDD -inst_pin VDD -all
global_net_connect  -net VSS -inst_pin VSS -all

# Power ring around the core
add_rings \
    -layer_name      {M7 M8} \
    -width           {2.0 2.0} \
    -spacing         {0.5 0.5} \
    -center          1 \
    -nets            {VDD VSS}

# Horizontal stripes
add_stripes \
    -layer           M7 \
    -direction       horizontal \
    -width           1.0 \
    -spacing         0.5 \
    -set_to_set_distance  20.0 \
    -start           10.0 \
    -nets            {VDD VSS}

# Vertical stripes
add_stripes \
    -layer           M8 \
    -direction       vertical \
    -width           1.0 \
    -spacing         0.5 \
    -set_to_set_distance  20.0 \
    -start           10.0 \
    -nets            {VDD VSS}

# Standard cell rail (M1)
sroute -nets {VDD VSS} \
       -connect {corePin} \
       -allowJogging 1 \
       -layerChangeRange {M1 M2}

# =============================================================================
# 5. WELL TAPS & END CAPS
# =============================================================================
add_well_taps \
    -cell  TAPCELL_X1 \
    -prefix WTAP \
    -max_distance 30

add_end_caps \
    -left_cap   DECAP_X4 \
    -right_cap  DECAP_X4 \
    -prefix ECAP

# =============================================================================
# 6. VERIFY & SAVE
# =============================================================================
check_floorplan     > $REPORT_DIR/floorplan_check.rpt
check_power         > $REPORT_DIR/power_check.rpt

report_floorplan    > $REPORT_DIR/floorplan_summary.rpt

save_design         $OUTPUT_DIR/${DESIGN_NAME}_fp.enc

# Write DEF for handoff
write_def -version 5.8 $OUTPUT_DIR/${DESIGN_NAME}_fp.def

echo "=== Floorplan complete ==="
