#!/bin/bash
# =============================================================================
# File         : run_drc_lvs.sh
# Description  : Calibre DRC and LVS runner for Stopwatch
# Tool         : Mentor Calibre nmDRC / nmLVS
# Usage        : bash scripts/run_drc_lvs.sh
# =============================================================================

set -e

DESIGN="stopwatch_top"
GDS="../pnr/outputs/${DESIGN}.gds"
NETLIST="../pnr/outputs/${DESIGN}_final_netlist.v"
PDK_RUNSET="/pdk/28nm/calibre"
REPORT_DIR="reports/calibre"

mkdir -p "$REPORT_DIR"

# =============================================================================
# DRC
# =============================================================================
echo "===> Running Calibre DRC <==="

calibre -drc \
    -hier \
    -spice  "$GDS" \
    -runset "$PDK_RUNSET/drc.runset" <<EOF
DRC CELL NAME YES $DESIGN
DRC LAYOUT PATH $GDS
DRC RESULTS DATABASE $REPORT_DIR/drc.results MEBES
DRC SUMMARY REPORT $REPORT_DIR/drc_summary.rpt
DRC MAXIMUM RESULTS 1000
DRC MAXIMUM VERTEX 4096
EOF

DRC_ERRS=$(grep -c "^DRC ERROR" $REPORT_DIR/drc_summary.rpt 2>/dev/null || echo 0)
echo "DRC finished — $DRC_ERRS error(s). See $REPORT_DIR/drc_summary.rpt"

# =============================================================================
# LVS
# =============================================================================
echo "===> Running Calibre LVS <==="

# Generate SPICE netlist from layout (extraction)
calibre -xact \
    -spice $REPORT_DIR/${DESIGN}_extracted.sp \
    -runset "$PDK_RUNSET/xact.runset" \
    "$GDS"

# LVS compare
calibre -lvs \
    -hier \
    -runset "$PDK_RUNSET/lvs.runset" <<EOF
LVS LAYOUT PATH $GDS
LVS LAYOUT PRIMARY $DESIGN
LVS SOURCE PATH $NETLIST
LVS SOURCE PRIMARY $DESIGN
LVS SOURCE SYSTEM VERILOG
LVS REPORT $REPORT_DIR/lvs.rpt
LVS REPORT OPTION NONE
LVS REPORT MAXIMUM 50
EOF

LVS_STATUS=$(grep "CORRECT\|INCORRECT" $REPORT_DIR/lvs.rpt | tail -1)
echo "LVS result: $LVS_STATUS"

# =============================================================================
# ERC (Electrical Rule Check)
# =============================================================================
echo "===> Running Calibre ERC <==="

calibre -erc \
    -runset "$PDK_RUNSET/erc.runset" \
    -spice  $REPORT_DIR/${DESIGN}_extracted.sp \
    > $REPORT_DIR/erc.rpt 2>&1

echo "ERC done. See $REPORT_DIR/erc.rpt"

# =============================================================================
# SUMMARY
# =============================================================================
echo ""
echo "========================================="
echo "  CALIBRE SIGN-OFF SUMMARY — $DESIGN"
echo "========================================="
echo "  DRC errors : $DRC_ERRS"
echo "  LVS status : $LVS_STATUS"
echo "========================================="
