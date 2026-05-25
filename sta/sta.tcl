# =============================================================================
# File         : sta.tcl
# Description  : PrimeTime STA script for Stopwatch (post-route sign-off)
# Tool         : Synopsys PrimeTime PX (power-aware)
# Usage        : pt_shell -f sta/sta.tcl | tee sta/reports/sta.log
# =============================================================================

# =============================================================================
# 0. SETTINGS
# =============================================================================
set DESIGN_NAME   "stopwatch_top"
set NETLIST       "../pnr/outputs/stopwatch_top_final_netlist.v"
set SDC_FILE      "../constraints/stopwatch.sdc"
set SPEF_SS       "../pnr/outputs/stopwatch_top.rcworst.spef"
set SPEF_TT       "../pnr/outputs/stopwatch_top.typical.spef"
set SPEF_FF       "../pnr/outputs/stopwatch_top.rcbest.spef"
set REPORT_DIR    "reports"

set LIB_SS   "/pdk/28nm/std_cells/lib/sc9_cln28hpm_base_rvt_ss_0p81v_m40c.db"
set LIB_TT   "/pdk/28nm/std_cells/lib/sc9_cln28hpm_base_rvt_tt_0p9v_25c.db"
set LIB_FF   "/pdk/28nm/std_cells/lib/sc9_cln28hpm_base_rvt_ff_0p99v_125c.db"

file mkdir $REPORT_DIR

# =============================================================================
# 1. CORNER ANALYSIS PROC
# =============================================================================
proc run_sta_corner {corner lib_db spef_file} {
    global DESIGN_NAME NETLIST SDC_FILE REPORT_DIR

    set_app_var target_library  $lib_db
    set_app_var link_library    "* $lib_db"

    read_verilog $NETLIST
    current_design $DESIGN_NAME
    link_design

    read_sdc -echo $SDC_FILE

    # Back-annotate parasitics
    read_parasitics \
        -keep_capacitive_coupling \
        -format spef \
        $spef_file

    # AOCVM / POCVM (On-chip variation)
    set_timing_derate -early 0.92 -cell_delay
    set_timing_derate -late  1.08 -cell_delay

    # Analysis mode
    set_analysis_mode -analysisType onChipVariation -cppr both

    # --- SETUP (max) ---
    update_timing -full
    report_timing \
        -delay_type max \
        -max_paths  20 \
        -nworst     3 \
        -path_type  full_clock_expanded \
        > $REPORT_DIR/${corner}_setup.rpt

    report_constraint -all_violators \
        > $REPORT_DIR/${corner}_setup_violations.rpt

    # --- HOLD (min) ---
    update_timing -full
    report_timing \
        -delay_type min \
        -max_paths  20 \
        -nworst     3 \
        -path_type  full_clock_expanded \
        > $REPORT_DIR/${corner}_hold.rpt

    report_constraint -all_violators -delay_type min \
        > $REPORT_DIR/${corner}_hold_violations.rpt

    # --- Area and Power ---
    report_area    -hierarchy      > $REPORT_DIR/${corner}_area.rpt
    report_power   -analysis_effort hi \
                   > $REPORT_DIR/${corner}_power.rpt

    # --- Clock ---
    report_clock_timing -type skew   > $REPORT_DIR/${corner}_skew.rpt
    report_clock_timing -type latency> $REPORT_DIR/${corner}_latency.rpt

    # --- Noise / SI ---
    report_si_bottleneck \
        -slack_lesser_than 0.100 \
        -all_nets           \
        > $REPORT_DIR/${corner}_si.rpt

    remove_design -all
}

# =============================================================================
# 2. RUN ALL CORNERS
# =============================================================================
# Worst-case Setup corner  (SS, low V, cold)
echo ">>> Running SS corner (setup) <<<"
run_sta_corner "SS" $LIB_SS $SPEF_SS

# Typical corner
echo ">>> Running TT corner <<<"
run_sta_corner "TT" $LIB_TT $SPEF_TT

# Best-case Hold corner  (FF, high V, hot)
echo ">>> Running FF corner (hold) <<<"
run_sta_corner "FF" $LIB_FF $SPEF_FF

# =============================================================================
# 3. SUMMARY
# =============================================================================
proc print_wns_tns {corner delay} {
    set f [open "reports/${corner}_${delay}.rpt" r]
    set content [read $f]; close $f
    regexp {WNS\s*=\s*([-\d.]+)} $content -> wns
    regexp {TNS\s*=\s*([-\d.]+)} $content -> tns
    puts [format "  %-8s %-8s | WNS = %8s ns  TNS = %10s ns" \
                 $corner $delay $wns $tns]
}

echo ""
echo "==========================================================="
echo "  STA SIGN-OFF SUMMARY  — $DESIGN_NAME"
echo "==========================================================="
echo "  Corner   Mode     | WNS             TNS"
echo "-----------------------------------------------------------"
print_wns_tns SS setup
print_wns_tns SS hold
print_wns_tns TT setup
print_wns_tns TT hold
print_wns_tns FF setup
print_wns_tns FF hold
echo "==========================================================="

exit
