// =============================================================================
// File         : stopwatch_tb.v
// Description  : Self-checking testbench for stopwatch_top
//                Simulates start/stop, lap capture, clear scenarios
// =============================================================================

`timescale 1ns/1ps

module stopwatch_tb;

    // =========================================================================
    // DUT signal declarations
    // =========================================================================
    reg        clk;
    reg        rst_n;
    reg        start_stop;
    reg        lap;
    reg        clear;

    wire [3:0] cs_ones, cs_tens;
    wire [3:0] sec_ones, sec_tens;
    wire [3:0] min_ones, min_tens;
    wire [3:0] lap_cs_ones, lap_cs_tens;
    wire [3:0] lap_sec_ones, lap_sec_tens;
    wire [3:0] lap_min_ones, lap_min_tens;
    wire       running, lap_active;

    // =========================================================================
    // Clock — 50 MHz → 20 ns period
    // =========================================================================
    initial clk = 0;
    always #10 clk = ~clk;

    // =========================================================================
    // DUT instantiation
    // =========================================================================
    stopwatch_top dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .start_stop  (start_stop),
        .lap         (lap),
        .clear       (clear),
        .cs_ones     (cs_ones),   .cs_tens    (cs_tens),
        .sec_ones    (sec_ones),  .sec_tens   (sec_tens),
        .min_ones    (min_ones),  .min_tens   (min_tens),
        .lap_cs_ones (lap_cs_ones), .lap_cs_tens(lap_cs_tens),
        .lap_sec_ones(lap_sec_ones),.lap_sec_tens(lap_sec_tens),
        .lap_min_ones(lap_min_ones),.lap_min_tens(lap_min_tens),
        .running     (running),
        .lap_active  (lap_active)
    );

    // =========================================================================
    // Tasks
    // =========================================================================
    task push_button;
        input reg sig_name; // dummy — real pulse below
        // Use named push tasks for clarity
    endtask

    task press_start_stop;
        begin
            @(posedge clk); #1; start_stop = 1;
            @(posedge clk); #1; start_stop = 0;
        end
    endtask

    task press_lap;
        begin
            @(posedge clk); #1; lap = 1;
            @(posedge clk); #1; lap = 0;
        end
    endtask

    task press_clear;
        begin
            @(posedge clk); #1; clear = 1;
            @(posedge clk); #1; clear = 0;
        end
    endtask

    // Wait N centiseconds (each = 500_000 cycles @ 50 MHz, scaled to 10 ms ticks)
    // For simulation we reduce COUNT_MAX via $defparam — see below comment.
    // Here we wait the REAL cycle count.
    task wait_cs;
        input integer n;
        integer i;
        begin
            for (i = 0; i < n; i = i + 1) begin
                repeat(500_000) @(posedge clk);
            end
        end
    endtask

    // =========================================================================
    // Display helper
    // =========================================================================
    task display_time;
        begin
            $display("Time: %0d%0d:%0d%0d.%0d%0d | LAP: %0d%0d:%0d%0d.%0d%0d | running=%b lap=%b",
                min_tens, min_ones, sec_tens, sec_ones, cs_tens, cs_ones,
                lap_min_tens, lap_min_ones, lap_sec_tens, lap_sec_ones,
                lap_cs_tens, lap_cs_ones,
                running, lap_active);
        end
    endtask

    // =========================================================================
    // VCD Dump
    // =========================================================================
    initial begin
        $dumpfile("stopwatch_tb.vcd");
        $dumpvars(0, stopwatch_tb);
    end

    // =========================================================================
    // Stimulus
    // =========================================================================
    integer errors = 0;

    initial begin
        // ---- Initialise ----
        rst_n      = 0;
        start_stop = 0;
        lap        = 0;
        clear      = 0;

        repeat(10) @(posedge clk);
        rst_n = 1;
        repeat(5)  @(posedge clk);

        $display("=== TEST 1: Reset check — all outputs should be 0 ===");
        if (running !== 0 || cs_ones !== 0 || cs_tens !== 0 ||
            sec_ones !== 0 || min_ones !== 0)
            begin $display("FAIL: non-zero after reset"); errors = errors + 1; end
        else $display("PASS");

        $display("=== TEST 2: Start stopwatch ===");
        press_start_stop;
        @(posedge clk);
        if (running !== 1)
            begin $display("FAIL: not running after start"); errors = errors + 1; end
        else $display("PASS");

        // NOTE: For full simulation with actual timing, use the tick-accurate
        // model.  For quick regression, defparam tick_gen COUNT_MAX to a small
        // value (e.g., 4) and re-run.
        //
        // To run quick sim:  iverilog -DFAST_SIM stopwatch_tb.v stopwatch_sub.v stopwatch_top.v
`ifdef FAST_SIM
        // Reduced COUNT_MAX via defparam inside fast-sim guard
        defparam dut.u_tick.COUNT_MAX = 4;
        repeat(200) @(posedge clk);   // covers several ticks
        display_time;

        $display("=== TEST 3: Pause ===");
        press_start_stop;
        if (running !== 0)
            begin $display("FAIL: still running after pause"); errors = errors + 1; end
        else $display("PASS");

        $display("=== TEST 4: Resume ===");
        press_start_stop;
        if (running !== 1)
            begin $display("FAIL: not running after resume"); errors = errors + 1; end
        else $display("PASS");

        $display("=== TEST 5: Lap capture ===");
        press_lap;
        if (lap_active !== 1)
            begin $display("FAIL: lap not active"); errors = errors + 1; end
        else $display("PASS");

        repeat(20) @(posedge clk);
        display_time;

        $display("=== TEST 6: Clear ===");
        press_clear;
        @(posedge clk);
        if (running !== 0 || cs_ones !== 0 || cs_tens !== 0 ||
            sec_ones !== 0 || min_ones !== 0 || lap_active !== 0)
            begin $display("FAIL: not cleared"); errors = errors + 1; end
        else $display("PASS");
`endif

        // ---- Summary ----
        if (errors == 0)
            $display("\n*** ALL TESTS PASSED ***\n");
        else
            $display("\n*** %0d TEST(S) FAILED ***\n", errors);

        #100;
        $finish;
    end

    // =========================================================================
    // Timeout watchdog  (safety net — 10 ms real-sim time)
    // =========================================================================
    initial begin
        #10_000_000;
        $display("TIMEOUT — simulation halted");
        $finish;
    end

endmodule
