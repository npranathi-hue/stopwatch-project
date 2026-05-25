// =============================================================================
// File         : stopwatch_sub.v
// Description  : All sub-modules for the Stopwatch design
// =============================================================================

`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// 2-Flop Synchronizer
// -----------------------------------------------------------------------------
module sync2 (
    input  wire clk,
    input  wire rst_n,
    input  wire d,
    output reg  q
);
    reg q0;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) {q, q0} <= 2'b00;
        else        {q, q0} <= {q0, d};
    end
endmodule


// -----------------------------------------------------------------------------
// Tick Generator — produces a single-cycle pulse every TICK_PERIOD_MS ms
// Parameters:
//   CLK_FREQ      : input clock in Hz  (default 50 MHz)
//   TICK_PERIOD_MS: desired tick in ms (default 10 ms)
// -----------------------------------------------------------------------------
module tick_gen #(
    parameter CLK_FREQ       = 50_000_000,
    parameter TICK_PERIOD_MS = 10
)(
    input  wire clk,
    input  wire rst_n,
    input  wire enable,
    output reg  tick
);
    localparam COUNT_MAX = (CLK_FREQ / 1000) * TICK_PERIOD_MS - 1; // 499_999
    localparam CNT_W     = $clog2(COUNT_MAX + 1);                   // 19 bits

    reg [CNT_W-1:0] cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt  <= {CNT_W{1'b0}};
            tick <= 1'b0;
        end else if (enable) begin
            if (cnt == COUNT_MAX[CNT_W-1:0]) begin
                cnt  <= {CNT_W{1'b0}};
                tick <= 1'b1;
            end else begin
                cnt  <= cnt + 1'b1;
                tick <= 1'b0;
            end
        end else begin
            tick <= 1'b0;
        end
    end
endmodule


// -----------------------------------------------------------------------------
// Generic 2-Digit BCD Counter
// Parameters:
//   MAX_TENS : maximum value of the tens digit  (e.g. 5 for seconds)
//   MAX_ONES : maximum value of the ones digit  (always 9)
// Carry is asserted for ONE cycle when counter wraps
// -----------------------------------------------------------------------------
module bcd_counter_2d #(
    parameter MAX_TENS = 9,
    parameter MAX_ONES = 9
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       clr,
    input  wire       en,
    output reg  [3:0] ones_out,
    output reg  [3:0] tens_out,
    output reg        carry
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ones_out <= 4'd0;
            tens_out <= 4'd0;
            carry    <= 1'b0;
        end else if (clr) begin
            ones_out <= 4'd0;
            tens_out <= 4'd0;
            carry    <= 1'b0;
        end else if (en) begin
            carry <= 1'b0;
            if (ones_out == MAX_ONES[3:0]) begin
                ones_out <= 4'd0;
                if (tens_out == MAX_TENS[3:0]) begin
                    tens_out <= 4'd0;
                    carry    <= 1'b1;   // overflow → propagate
                end else begin
                    tens_out <= tens_out + 1'b1;
                end
            end else begin
                ones_out <= ones_out + 1'b1;
            end
        end else begin
            carry <= 1'b0;
        end
    end
endmodule


// -----------------------------------------------------------------------------
// Control FSM
// States: IDLE → RUNNING ↔ PAUSED, LAP sub-state
//
//  start_stop edge  : IDLE→RUNNING, RUNNING→PAUSED, PAUSED→RUNNING
//  lap edge         : RUNNING→RUNNING+lap_active toggle
//  clr edge         : any state → IDLE
// -----------------------------------------------------------------------------
module ctrl_fsm (
    input  wire clk,
    input  wire rst_n,
    input  wire ss_in,      // synchronised start/stop (level, debounced)
    input  wire lap_in,     // synchronised lap button
    input  wire clr_in,     // synchronised clear
    output reg  running,
    output reg  lap_active
);
    // Edge-detect
    reg ss_prev, lap_prev, clr_prev;
    wire ss_rise  = ss_in  & ~ss_prev;
    wire lap_rise = lap_in & ~lap_prev;
    wire clr_rise = clr_in & ~clr_prev;

    // FSM encoding
    localparam IDLE    = 2'b00;
    localparam RUN     = 2'b01;
    localparam PAUSE   = 2'b10;
    reg [1:0] state;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= IDLE;
            running    <= 1'b0;
            lap_active <= 1'b0;
            ss_prev    <= 1'b0;
            lap_prev   <= 1'b0;
            clr_prev   <= 1'b0;
        end else begin
            ss_prev  <= ss_in;
            lap_prev <= lap_in;
            clr_prev <= clr_in;

            if (clr_rise) begin
                state      <= IDLE;
                running    <= 1'b0;
                lap_active <= 1'b0;
            end else begin
                case (state)
                    IDLE: begin
                        if (ss_rise) begin
                            state   <= RUN;
                            running <= 1'b1;
                        end
                    end
                    RUN: begin
                        if (ss_rise) begin
                            state   <= PAUSE;
                            running <= 1'b0;
                        end else if (lap_rise) begin
                            lap_active <= ~lap_active;  // toggle lap display
                        end
                    end
                    PAUSE: begin
                        if (ss_rise) begin
                            state   <= RUN;
                            running <= 1'b1;
                        end
                    end
                    default: state <= IDLE;
                endcase
            end
        end
    end
endmodule


// -----------------------------------------------------------------------------
// Lap Register — latches the live BCD time when lap is pressed
// -----------------------------------------------------------------------------
module lap_reg (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       lap_en,
    input  wire       clr,
    // Live inputs
    input  wire [3:0] live_cs_ones,  live_cs_tens,
    input  wire [3:0] live_sec_ones, live_sec_tens,
    input  wire [3:0] live_min_ones, live_min_tens,
    // Latched outputs
    output reg  [3:0] lap_cs_ones,  lap_cs_tens,
    output reg  [3:0] lap_sec_ones, lap_sec_tens,
    output reg  [3:0] lap_min_ones, lap_min_tens
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            {lap_cs_ones, lap_cs_tens}   <= 8'd0;
            {lap_sec_ones, lap_sec_tens} <= 8'd0;
            {lap_min_ones, lap_min_tens} <= 8'd0;
        end else if (clr) begin
            {lap_cs_ones, lap_cs_tens}   <= 8'd0;
            {lap_sec_ones, lap_sec_tens} <= 8'd0;
            {lap_min_ones, lap_min_tens} <= 8'd0;
        end else if (lap_en) begin
            lap_cs_ones  <= live_cs_ones;
            lap_cs_tens  <= live_cs_tens;
            lap_sec_ones <= live_sec_ones;
            lap_sec_tens <= live_sec_tens;
            lap_min_ones <= live_min_ones;
            lap_min_tens <= live_min_tens;
        end
    end
endmodule
