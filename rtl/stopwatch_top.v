// =============================================================================
// Project      : Stopwatch Physical Design
// File         : stopwatch_top.v
// Description  : Top-level stopwatch RTL module
//                Resolution : 10ms | Max : 99 min 59 sec 99 cs
// Clock        : 50 MHz input
// Author       : Physical Design Engineer
// =============================================================================

`timescale 1ns/1ps

module stopwatch_top (
    // ---- Global Signals ----
    input  wire        clk,          // 50 MHz system clock
    input  wire        rst_n,        // Active-low async reset

    // ---- Control Inputs ----
    input  wire        start_stop,   // Toggle: start / pause
    input  wire        lap,          // Capture lap time
    input  wire        clear,        // Reset counters to zero

    // ---- Live Time Outputs (BCD) ----
    output wire [3:0]  cs_ones,      // Centiseconds ones  (0–9)
    output wire [3:0]  cs_tens,      // Centiseconds tens  (0–9)
    output wire [3:0]  sec_ones,     // Seconds ones       (0–9)
    output wire [3:0]  sec_tens,     // Seconds tens       (0–5)
    output wire [3:0]  min_ones,     // Minutes ones       (0–9)
    output wire [3:0]  min_tens,     // Minutes tens       (0–9)

    // ---- Lap Time Outputs (BCD) ----
    output wire [3:0]  lap_cs_ones,
    output wire [3:0]  lap_cs_tens,
    output wire [3:0]  lap_sec_ones,
    output wire [3:0]  lap_sec_tens,
    output wire [3:0]  lap_min_ones,
    output wire [3:0]  lap_min_tens,

    // ---- Status ----
    output wire        running,      // 1 = counting
    output wire        lap_active    // 1 = lap display frozen
);

    // =========================================================================
    // Internal wires
    // =========================================================================
    wire        tick_10ms;           // 1-cycle pulse every 10 ms
    wire        ss_sync, lap_sync, clr_sync;
    wire        cs_carry, sec_carry, min_carry;

    // =========================================================================
    // Input Synchroniser  (2-FF for metastability)
    // =========================================================================
    sync2 u_sync_ss  (.clk(clk), .rst_n(rst_n), .d(start_stop), .q(ss_sync));
    sync2 u_sync_lap (.clk(clk), .rst_n(rst_n), .d(lap),        .q(lap_sync));
    sync2 u_sync_clr (.clk(clk), .rst_n(rst_n), .d(clear),      .q(clr_sync));

    // =========================================================================
    // Control FSM
    // =========================================================================
    ctrl_fsm u_ctrl (
        .clk        (clk),
        .rst_n      (rst_n),
        .ss_in      (ss_sync),
        .lap_in     (lap_sync),
        .clr_in     (clr_sync),
        .running    (running),
        .lap_active (lap_active)
    );

    // =========================================================================
    // 10 ms Tick Generator  (50 MHz → 500 000 cycles)
    // =========================================================================
    tick_gen #(.CLK_FREQ(50_000_000), .TICK_PERIOD_MS(10))
    u_tick (
        .clk    (clk),
        .rst_n  (rst_n),
        .enable (running),
        .tick   (tick_10ms)
    );

    // =========================================================================
    // BCD Centisecond Counter  (0–99, increments every 10 ms)
    // =========================================================================
    bcd_counter_2d #(.MAX_TENS(9), .MAX_ONES(9))
    u_cs (
        .clk      (clk),
        .rst_n    (rst_n),
        .clr      (clr_sync),
        .en       (tick_10ms),
        .ones_out (cs_ones),
        .tens_out (cs_tens),
        .carry    (cs_carry)
    );

    // =========================================================================
    // BCD Second Counter  (0–59)
    // =========================================================================
    bcd_counter_2d #(.MAX_TENS(5), .MAX_ONES(9))
    u_sec (
        .clk      (clk),
        .rst_n    (rst_n),
        .clr      (clr_sync),
        .en       (cs_carry),
        .ones_out (sec_ones),
        .tens_out (sec_tens),
        .carry    (sec_carry)
    );

    // =========================================================================
    // BCD Minute Counter  (0–99)
    // =========================================================================
    bcd_counter_2d #(.MAX_TENS(9), .MAX_ONES(9))
    u_min (
        .clk      (clk),
        .rst_n    (rst_n),
        .clr      (clr_sync),
        .en       (sec_carry),
        .ones_out (min_ones),
        .tens_out (min_tens),
        .carry    (min_carry)      // wraps at 99:59.99
    );

    // =========================================================================
    // Lap Register  (captures live time on lap pulse)
    // =========================================================================
    lap_reg u_lap (
        .clk         (clk),
        .rst_n       (rst_n),
        .lap_en      (lap_sync & lap_active),
        .clr         (clr_sync),
        .live_cs_ones(cs_ones),   .live_cs_tens(cs_tens),
        .live_sec_ones(sec_ones), .live_sec_tens(sec_tens),
        .live_min_ones(min_ones), .live_min_tens(min_tens),
        .lap_cs_ones (lap_cs_ones), .lap_cs_tens(lap_cs_tens),
        .lap_sec_ones(lap_sec_ones),.lap_sec_tens(lap_sec_tens),
        .lap_min_ones(lap_min_ones),.lap_min_tens(lap_min_tens)
    );

endmodule
