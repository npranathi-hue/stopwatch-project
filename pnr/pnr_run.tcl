# =============================================================================
# File         : pnr_run.tcl
# Description  : Full Place-and-Route script for Stopwatch — Cadence Innovus
# Stages       : Placement → CTS → Routing → Post-Route Opt → Signoff
# Usage        : innovus -init pnr/pnr_run.tcl -log pnr/reports/pnr.log
# =============================================================================

# =============================================================================
# 0. SETTINGS
# =============================================================================
set DESIGN_NAME  "stopwatch_top"
set FP_DB        "outputs/stopwatch_top_fp.enc"
set REPORT_DIR   "reports"
set OUTPUT_DIR   "outputs"

# RC corners (must match .capTbl entries)
set CORNER_SS    "ss_0p81v_m40c"
set CORNER_TT    "tt_0p9v_25c"
set CORNER_FF    "ff_0p99v_125c"

file mkdir $REPORT_DIR
file mkdir $OUTPUT_DIR

# Restore post-floorplan database
restore_design $FP_DB $DESIGN_NAME

# =============================================================================
# 1. PRE-PLACE TIMING ANALYSIS
# =============================================================================
set_analysis_mode -analysisType onChipVariation -cppr both
time_design -preCTS -outDir $REPORT_DIR/preCTS_timing

# =============================================================================
# 2. PLACEMENT
# =============================================================================
set_place_opt_mode \
    -effort            high \
    -congestion_effort high \
    -timing_driven     true

place_design -concurrent_macros

# Detailed placement legalization
refine_placement -hold_fixing on

# Tie cells
add_tie_cells -cells {TIEHIX1 TIELOX1} -prefix TIE -max_fanout 8

check_placement -verbose > $REPORT_DIR/placement_check.rpt

report_density           > $REPORT_DIR/density.rpt

# =============================================================================
# 3. PRE-CTS OPTIMIZATION
# =============================================================================
optDesign -preCTS -outDir $REPORT_DIR/preCTS_opt

# =============================================================================
# 4. CLOCK TREE SYNTHESIS (CTS)
# =============================================================================
set_ccopt_property target_max_trans  0.100
set_ccopt_property target_skew       0.050
set_ccopt_property max_fanout        20
set_ccopt_property buffer_cells      {CLKBUF_X1 CLKBUF_X2 CLKBUF_X4 CLKBUF_X8}
set_ccopt_property clock_cells       {CLKBUF_X1 CLKBUF_X2 CLKBUF_X4}

ccopt_design \
    -cts \
    -report_prefix $REPORT_DIR/cts

report_ccopt_clock_trees  > $REPORT_DIR/cts_clock_trees.rpt
report_ccopt_skew_groups  > $REPORT_DIR/cts_skew.rpt

# =============================================================================
# 5. POST-CTS OPTIMIZATION
# =============================================================================
set_analysis_mode -setup -hold

optDesign -postCTS            -outDir $REPORT_DIR/postCTS_opt_setup
optDesign -postCTS -hold      -outDir $REPORT_DIR/postCTS_opt_hold

time_design -postCTS          -outDir $REPORT_DIR/postCTS_timing

# =============================================================================
# 6. ROUTING
# =============================================================================
set_route_mode_options \
    -detail_route_use_multi_cut_via_effort  high

set_detail_route_options \
    -timing_driven           1 \
    -crosstalk_driven        1 \
    -antenna_fix_method      diode

route_design \
    -global_detail \
    -via_opt \
    -antenna

# =============================================================================
# 7. POST-ROUTE OPTIMIZATION
# =============================================================================
optDesign -postRoute          -outDir $REPORT_DIR/postRoute_opt_setup
optDesign -postRoute -hold    -outDir $REPORT_DIR/postRoute_opt_hold

# Crosstalk fix
optDesign -postRoute -si      -outDir $REPORT_DIR/postRoute_opt_si

# =============================================================================
# 8. PHYSICAL VERIFICATION — DRC / LVS
# =============================================================================
verify_drc   -report $REPORT_DIR/drc.rpt
verify_lvs   -report $REPORT_DIR/lvs.rpt

check_connectivity \
    -type all \
    -error 1000 \
    -warning 50   > $REPORT_DIR/connectivity.rpt

verify_ac_limit    > $REPORT_DIR/ac_check.rpt

# Antenna check
verify_antenna       -report $REPORT_DIR/antenna.rpt

# =============================================================================
# 9. POST-ROUTE TIMING REPORTS
# =============================================================================
time_design -postRoute         -outDir $REPORT_DIR/postRoute_timing_setup
time_design -postRoute -hold   -outDir $REPORT_DIR/postRoute_timing_hold

report_timing \
    -max_paths 20 -nworst 3 \
    -delay_type max           > $REPORT_DIR/final_setup.rpt

report_timing \
    -max_paths 20 -nworst 3 \
    -delay_type min           > $REPORT_DIR/final_hold.rpt

report_power                  > $REPORT_DIR/final_power.rpt
report_area                   > $REPORT_DIR/final_area.rpt
report_qor                    > $REPORT_DIR/final_qor.rpt

# =============================================================================
# 10. METAL FILL
# =============================================================================
add_metal_fill \
    -layer             {M1 M2 M3 M4 M5 M6 M7 M8} \
    -fill_gap          0.2 \
    -density_target    30 \
    -fix_drc           1

# =============================================================================
# 11. WRITE OUTPUTS
# =============================================================================
# Final design database
save_design $OUTPUT_DIR/${DESIGN_NAME}_final.enc

# GDSII (tape-out)
write_stream \
    -format      gds2 \
    -lib_name    $DESIGN_NAME \
    -mapfile     /pdk/28nm/gds_layer_map.map \
    $OUTPUT_DIR/${DESIGN_NAME}.gds

# LEF (abstract for integration)
write_lef_abstract \
    -5.8 \
    -stripePin \
    $OUTPUT_DIR/${DESIGN_NAME}_abstract.lef

# Verilog netlist (post-route, for LVS and gate-sim)
write_netlist $OUTPUT_DIR/${DESIGN_NAME}_final_netlist.v

# SPEF (parasitics for STA)
write_parasitics \
    -output    $OUTPUT_DIR/${DESIGN_NAME} \
    -format    spef

# SDF (gate-level simulation timing)
write_sdf \
    -version   2.1 \
    -precision 4 \
    $OUTPUT_DIR/${DESIGN_NAME}_final.sdf

# DEF
write_def -version 5.8 $OUTPUT_DIR/${DESIGN_NAME}_final.def

echo "=== PnR complete. Check reports/ for QoR ==="
exit
