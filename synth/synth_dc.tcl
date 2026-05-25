#!/usr/bin/env dc_shell-xg-t -f
# =============================================================================
# File         : synth_dc.tcl
# Description  : Synopsys Design Compiler synthesis script for Stopwatch
# Tool         : dc_shell-xg-t (topographical mode)
# Usage        : dc_shell-xg-t -f synth/synth_dc.tcl | tee synth/reports/dc_run.log
# =============================================================================

# ---- suppress minor messages ----
set_app_var sh_new_variable_message false

# =============================================================================
# 0. PATHS & SETTINGS
# =============================================================================
set DESIGN_NAME   "stopwatch_top"
set RTL_DIR       "../rtl"
set CONSTRAINTS   "../constraints/stopwatch.sdc"
set REPORT_DIR    "reports"
set OUTPUT_DIR    "outputs"

set TECH_LIB_PATH "/pdk/28nm/std_cells/db"
set LIB_SS        "sc9_cln28hpm_base_rvt_ss_0p81v_m40c.db"
set LIB_TT        "sc9_cln28hpm_base_rvt_tt_0p9v_25c.db"
set LIB_FF        "sc9_cln28hpm_base_rvt_ff_0p99v_125c.db"
set MW_TECH_FILE  "/pdk/28nm/milkyway/sc9_cln28hpm_base_rvt.tf"
set MW_CEL_LIB    "/pdk/28nm/milkyway/sc9_cln28hpm_base_rvt"

file mkdir $REPORT_DIR
file mkdir $OUTPUT_DIR

# =============================================================================
# 1. LIBRARY SETUP
# =============================================================================
set target_library  "$TECH_LIB_PATH/$LIB_SS"
set link_library    "* $TECH_LIB_PATH/$LIB_SS \
                       $TECH_LIB_PATH/$LIB_TT \
                       $TECH_LIB_PATH/$LIB_FF"
set symbol_library  ""

# Milkyway for topographical mode
set_app_var mw_design_library "$OUTPUT_DIR/${DESIGN_NAME}_mw"

create_mw_lib \
    -technology  $MW_TECH_FILE \
    -mw_reference_library $MW_CEL_LIB \
    "$OUTPUT_DIR/${DESIGN_NAME}_mw"

open_mw_lib "$OUTPUT_DIR/${DESIGN_NAME}_mw"

# =============================================================================
# 2. READ RTL
# =============================================================================
define_design_lib WORK -path "$OUTPUT_DIR/WORK"

analyze -format verilog -library WORK \
    [list $RTL_DIR/stopwatch_sub.v \
          $RTL_DIR/stopwatch_top.v]

elaborate $DESIGN_NAME -library WORK

current_design $DESIGN_NAME
link

# =============================================================================
# 3. APPLY CONSTRAINTS
# =============================================================================
source $CONSTRAINTS
set_fix_hold [get_clocks CLK_50M]

# =============================================================================
# 4. PRE-SYNTHESIS CHECKS
# =============================================================================
check_design              > $REPORT_DIR/pre_synth_check.rpt
check_timing              >> $REPORT_DIR/pre_synth_check.rpt

# =============================================================================
# 5. COMPILE STRATEGY
# =============================================================================
# Flatten hierarchy for better QoR; ungroup the tick_gen (large counter)
set_ungroup [get_cells u_tick] false

# Compile — first pass (fast, no optimization)
compile_ultra -no_autoungroup -no_boundary_optimization

# Incremental compile for timing closure
compile_ultra -incremental

# =============================================================================
# 6. POST-SYNTHESIS REPORTS
# =============================================================================
report_timing  -max_paths 10 -nworst 3 \
               -delay_type max          > $REPORT_DIR/timing_setup.rpt
report_timing  -max_paths 10 -nworst 3 \
               -delay_type min          > $REPORT_DIR/timing_hold.rpt
report_area    -hierarchy               > $REPORT_DIR/area.rpt
report_power   -analysis_effort hi      > $REPORT_DIR/power.rpt
report_qor                              > $REPORT_DIR/qor.rpt
report_constraint -all_violators        > $REPORT_DIR/constraint_violations.rpt
report_clock_gating                     > $REPORT_DIR/clock_gating.rpt

# =============================================================================
# 7. OUTPUTS
# =============================================================================
# Netlist (Verilog)
write -hierarchy -format verilog -output $OUTPUT_DIR/${DESIGN_NAME}_netlist.v

# SDC for PnR
write_sdc -nosplit $OUTPUT_DIR/${DESIGN_NAME}_post_synth.sdc

# SDF for gate-sim
write_sdf $OUTPUT_DIR/${DESIGN_NAME}.sdf

# Milkyway CEL
write_milkyway -overwrite -output $DESIGN_NAME

# Design exchange format
write -format ddc -hierarchy -output $OUTPUT_DIR/${DESIGN_NAME}.ddc

# =============================================================================
# 8. DONE
# =============================================================================
echo "=== Synthesis complete. QoR summary ==="
report_qor
exit
