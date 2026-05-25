# =============================================================================
# File         : stopwatch.sdc
# Description  : Synopsys Design Constraints for Stopwatch Design
# Technology   : Generic 28nm (adapt library names for your PDK)
# Clock        : 50 MHz (20 ns period)
# =============================================================================

# -----------------------------------------------------------------------------
# 1. Create Primary Clock
# -----------------------------------------------------------------------------
create_clock -name CLK_50M \
             -period 20.000 \
             -waveform {0 10} \
             [get_ports clk]

# -----------------------------------------------------------------------------
# 2. Clock Uncertainty (Jitter + Skew)
#    Setup: 300 ps  |  Hold: 100 ps
# -----------------------------------------------------------------------------
set_clock_uncertainty -setup 0.300 [get_clocks CLK_50M]
set_clock_uncertainty -hold  0.100 [get_clocks CLK_50M]

# -----------------------------------------------------------------------------
# 3. Clock Transition (target after CTS)
# -----------------------------------------------------------------------------
set_clock_transition 0.100 [get_clocks CLK_50M]

# -----------------------------------------------------------------------------
# 4. Clock Latency (pre-CTS estimated; will be overridden by CTS results)
# -----------------------------------------------------------------------------
set_clock_latency -source 0.500 [get_clocks CLK_50M]
set_clock_latency        0.800 [get_clocks CLK_50M]

# -----------------------------------------------------------------------------
# 5. Input Delays  (relative to CLK_50M)
#    Buttons assumed to have external FF or debounce circuit registered at PCB
#    Model:  input arrives 2 ns after clock edge  (slow board path)
# -----------------------------------------------------------------------------
set_input_delay -clock CLK_50M -max 2.000 [get_ports rst_n]
set_input_delay -clock CLK_50M -min 0.200 [get_ports rst_n]

set_input_delay -clock CLK_50M -max 2.000 [get_ports start_stop]
set_input_delay -clock CLK_50M -min 0.200 [get_ports start_stop]

set_input_delay -clock CLK_50M -max 2.000 [get_ports lap]
set_input_delay -clock CLK_50M -min 0.200 [get_ports lap]

set_input_delay -clock CLK_50M -max 2.000 [get_ports clear]
set_input_delay -clock CLK_50M -min 0.200 [get_ports clear]

# -----------------------------------------------------------------------------
# 6. Output Delays
#    BCD digits drive 7-segment decoder on PCB — board trace + decoder delay
# -----------------------------------------------------------------------------
set BCD_PORTS [get_ports {cs_ones[*] cs_tens[*] sec_ones[*] sec_tens[*] \
                           min_ones[*] min_tens[*] \
                           lap_cs_ones[*] lap_cs_tens[*] \
                           lap_sec_ones[*] lap_sec_tens[*] \
                           lap_min_ones[*] lap_min_tens[*] \
                           running lap_active}]

set_output_delay -clock CLK_50M -max 3.000 $BCD_PORTS
set_output_delay -clock CLK_50M -min 0.000 $BCD_PORTS

# -----------------------------------------------------------------------------
# 7. Drive Strength on Input Ports
# -----------------------------------------------------------------------------
set_driving_cell -library sc9_cln28hpm_base_rvt_ss_0p81v_m40c \
                 -lib_cell BUFX4 \
                 [all_inputs]

# -----------------------------------------------------------------------------
# 8. Load on Output Ports
# -----------------------------------------------------------------------------
set_load -pin_load 0.020 $BCD_PORTS    ;# 20 fF PCB + package model

# -----------------------------------------------------------------------------
# 9. Timing Exceptions
# -----------------------------------------------------------------------------
# Lap register outputs are multicycle — data is only sampled when lap_en is
# asserted (low frequency event).  Allow 2-cycle path.
set_multicycle_path -setup 2 -from [get_cells u_lap/*] -to [get_ports lap_*]
set_multicycle_path -hold  1 -from [get_cells u_lap/*] -to [get_ports lap_*]

# Tick-generator carry is a long chain; relax with false-path for hold
set_false_path -hold -through [get_nets tick_10ms]

# Async reset is not a timing path
set_false_path -from [get_ports rst_n]

# -----------------------------------------------------------------------------
# 10. Operating Conditions
# -----------------------------------------------------------------------------
set_operating_conditions -library sc9_cln28hpm_base_rvt_ss_0p81v_m40c \
                          ss_0p81v_m40c

# -----------------------------------------------------------------------------
# 11. Wire Load Model (pre-layout estimation)
# -----------------------------------------------------------------------------
set_wire_load_model -name wlm_10000 \
                    -library sc9_cln28hpm_base_rvt_ss_0p81v_m40c

# -----------------------------------------------------------------------------
# 12. Design Rule Constraints
# -----------------------------------------------------------------------------
set_max_transition 0.500 [current_design]
set_max_fanout     20    [current_design]
set_max_capacitance 0.200 [current_design]

# =============================================================================
# End of SDC
# =============================================================================
