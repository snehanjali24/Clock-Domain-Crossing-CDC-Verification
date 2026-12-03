`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 19.07.2026 14:59:53
// Design Name: 
// Module Name: tb_reset_sync
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


`timescale 1ns / 1ps
 
module tb_reset_sync;
 
    //-------------------------------------------------------------------
    // Test control parameters
    //-------------------------------------------------------------------
    parameter NUM_RANDOM_TESTS = 60;     //The testbench performs 60 randomized reset assertion/deassertion cycles.
    parameter GLOBAL_TIMEOUT   = 50000; // Maximum simulation duration is 50,000 ns.
 
    //Defines four independent destination clock periods.
    parameter PERIOD_A = 10; // 100 MHz, SYNC_STAGES = 2 (baseline)
    parameter PERIOD_B = 7;  // ~142 MHz, SYNC_STAGES = 3
    parameter PERIOD_C = 33; // ~30 MHz,  SYNC_STAGES = 2 (slow clock)
    parameter PERIOD_D = 3;  // ~333 MHz, SYNC_STAGES = 4 (fast clock, deep chain)
 
    //-------------------------------------------------------------------
    // DUT interconnect
    //-------------------------------------------------------------------
    reg  async_rst_n;      //Common asynchronous reset input.
    reg  clkA, clkB, clkC, clkD;     //Four destination clocks.
    wire sync_rst_nA, sync_rst_nB, sync_rst_nC, sync_rst_nD;    //Four synchronized reset outputs.
 
    //-------------------------------------------------------------------
    // Scoreboard
    //-------------------------------------------------------------------
    integer error_count;     //Counts failed checks.
    integer check_count;     //Counts total checks.
 
    //-------------------------------------------------------------------
    // DUT instances
    //-------------------------------------------------------------------
 //Creates the first reset synchronizer with two stages. 
 reset_sync #(.SYNC_STAGES(2)) dutA (
        .clk         (clkA),
        .async_rst_n (async_rst_n),
        .sync_rst_n  (sync_rst_nA)
    );

 //Creates a three-stage synchronizer.
    reset_sync #(.SYNC_STAGES(3)) dutB (
        .clk         (clkB),
        .async_rst_n (async_rst_n),
        .sync_rst_n  (sync_rst_nB)
    );

 //Creates another two-stage synchronizer with a different clock frequency.
    reset_sync #(.SYNC_STAGES(2)) dutC (
        .clk         (clkC),
        .async_rst_n (async_rst_n),
        .sync_rst_n  (sync_rst_nC)
    );

 //Creates a four-stage synchronizer.
    reset_sync #(.SYNC_STAGES(4)) dutD (
        .clk         (clkD),
        .async_rst_n (async_rst_n),
        .sync_rst_n  (sync_rst_nD)
    );
 
    //-------------------------------------------------------------------
    // Clock generation
    //-------------------------------------------------------------------
   
 //Initializes the clock.Generates a continuous square wave.Uses half the clock period for each transition.
    initial clkA = 1'b0;      
    always #(PERIOD_A/2.0) clkA = ~clkA;
 
    initial clkB = 1'b0;
    always #(PERIOD_B/2.0) clkB = ~clkB;
 
    initial clkC = 1'b0;
    always #(PERIOD_C/2.0) clkC = ~clkC;
 
    initial clkD = 1'b0;
    always #(PERIOD_D/2.0) clkD = ~clkD;
 
    //-------------------------------------------------------------------
    // Helper function: bounded non-negative pseudo-random delay
    //-------------------------------------------------------------------
    function integer rand_range;      //Defines a reusable function returning an integer.
        input integer max_val;         //Accepts the maximum random range.
        integer r;                 //Declares a temporary variable.
        begin
         r = $random % (max_val + 1);       //Generates a bounded random number.
         if (r < 0) r = -r;               //Converts negative results to positive values.
            rand_range = r;             //Returns the result.
        end
    endfunction
 
    //=====================================================================
    // CHECKER SET - Domain A (SYNC_STAGES = 2)
    //=====================================================================
    always @(negedge async_rst_n) begin
        #1;
        check_count = check_count + 1;

     //Checks whether the synchronized reset output is zero.This verifies asynchronous assertion.
        if (sync_rst_nA !== 1'b0) begin
            error_count = error_count + 1;
            $display("[FAIL][%0t] Domain A: sync_rst_n did not assert immediately", $time);
        end
    end
 
 always @(posedge async_rst_n) begin         //Triggers whenever reset is released.
        fork                       //Starts two parallel processes.
            begin : main_check_A
                integer i;
//Waits for two positive edges of clock A.This is the expected deassertion latency for two synchronizer stages.
                for (i = 1; i <= 2; i = i + 1)
                    @(posedge clkA);
                #1;
                check_count = check_count + 1;
             if (sync_rst_nA !== 1'b1) begin         //Checks whether the output has become inactive.
                    error_count = error_count + 1;
                    $display("[FAIL][%0t] Domain A: sync_rst_n did not deassert on expected edge", $time);
                end
                disable watch_reassert_A;
            end
            begin : watch_reassert_A            //Watches for a new reset assertion.
             @(negedge async_rst_n);           //If reset is reasserted before the deassertion check finishes, the old check is cancelled.
                disable main_check_A;
            end
        join             //Waits for the parallel forked processes to complete.
    end
 
    //=====================================================================
    // CHECKER SET - Domain B (SYNC_STAGES = 3)
    //=====================================================================
    always @(negedge async_rst_n) begin
        #1;
        check_count = check_count + 1;
        if (sync_rst_nB !== 1'b0) begin
            error_count = error_count + 1;
            $display("[FAIL][%0t] Domain B: sync_rst_n did not assert immediately", $time);
        end
    end
 
    always @(posedge async_rst_n) begin
        fork
            begin : main_check_B
                integer i;
                for (i = 1; i <= 3; i = i + 1)
                    @(posedge clkB);
                #1;
                check_count = check_count + 1;
                if (sync_rst_nB !== 1'b1) begin
                    error_count = error_count + 1;
                    $display("[FAIL][%0t] Domain B: sync_rst_n did not deassert on expected edge", $time);
                end
                disable watch_reassert_B;
            end
            begin : watch_reassert_B
                @(negedge async_rst_n);
                disable main_check_B;
            end
        join
    end
 
    //=====================================================================
    // CHECKER SET - Domain C (SYNC_STAGES = 2, slow clock)
    //=====================================================================
    always @(negedge async_rst_n) begin
        #1;
        check_count = check_count + 1;
        if (sync_rst_nC !== 1'b0) begin
            error_count = error_count + 1;
            $display("[FAIL][%0t] Domain C: sync_rst_n did not assert immediately", $time);
        end
    end
 
    always @(posedge async_rst_n) begin
        fork
            begin : main_check_C
                integer i;
                for (i = 1; i <= 2; i = i + 1)
                    @(posedge clkC);
                #1;
                check_count = check_count + 1;
                if (sync_rst_nC !== 1'b1) begin
                    error_count = error_count + 1;
                    $display("[FAIL][%0t] Domain C: sync_rst_n did not deassert on expected edge", $time);
                end
                disable watch_reassert_C;
            end
            begin : watch_reassert_C
                @(negedge async_rst_n);
                disable main_check_C;
            end
        join
    end
 
    //=====================================================================
    // CHECKER SET - Domain D (SYNC_STAGES = 4, fast clock)
    //=====================================================================
    always @(negedge async_rst_n) begin
        #1;
        check_count = check_count + 1;
        if (sync_rst_nD !== 1'b0) begin
            error_count = error_count + 1;
            $display("[FAIL][%0t] Domain D: sync_rst_n did not assert immediately", $time);
        end
    end
 
    always @(posedge async_rst_n) begin
        fork
            begin : main_check_D
                integer i;
                for (i = 1; i <= 4; i = i + 1)
                    @(posedge clkD);
                #1;
                check_count = check_count + 1;
                if (sync_rst_nD !== 1'b1) begin
                    error_count = error_count + 1;
                    $display("[FAIL][%0t] Domain D: sync_rst_n did not deassert on expected edge", $time);
                end
                disable watch_reassert_D;
            end
            begin : watch_reassert_D
                @(negedge async_rst_n);
                disable main_check_D;
            end
        join
    end
 
    //-------------------------------------------------------------------
    // Global timeout watchdog
    //-------------------------------------------------------------------
    initial begin
        #GLOBAL_TIMEOUT;          //Waits until the timeout limit.
        $display("[FAIL] TIMEOUT: simulation did not complete in time");
        $display("=====================================================");
        $display(" RESULT: FAIL (TIMEOUT)");
        $display("=====================================================");
        $finish;
    end
 
    //-------------------------------------------------------------------
    // Main stimulus
    //-------------------------------------------------------------------
    integer test_idx;           //Loop counter.
    integer delay_val, width_val;          //Time before the next reset assertion,Reset pulse width.

 //Initializes counters.
    initial begin
        error_count = 0;
        check_count = 0;
 
        $display("=====================================================");
        $display(" Reset Synchronizer Testbench - Starting");
        $display("=====================================================");
 
        // ---------------------------------------------------------------
        // Phase 0: Power-on reset hold
        // ---------------------------------------------------------------

     //Asserts reset initially for 97 ns, then releases it.The additional delay allows the four domains to complete reset deassertion.
        async_rst_n = 1'b0;
        #97; // hold well past all domains' clock periods
        async_rst_n = 1'b1;
        #200;
 
        // ---------------------------------------------------------------
        // Phase 1: Randomized assert/deassert traffic across all domains
        // ---------------------------------------------------------------
     for (test_idx = 0; test_idx < NUM_RANDOM_TESTS; test_idx = test_idx + 1) begin           //Runs 60 randomized reset cycles
            delay_val = rand_range(80) + 5;   // Waits a random stable period between 5 and 85 ns.
            #delay_val;        //Asserts reset.
 
            async_rst_n = 1'b0;
            width_val = rand_range(40) + 2;   // Keeps reset asserted for a random duration between 2 and 42 ns.
            #width_val;
            async_rst_n = 1'b1;         //Releases reset.
        end
 
        #200;
 
        // ---------------------------------------------------------------
        // Phase 2: Sub-clock-period glitch pulses (tests async assert path
        // with pulses shorter than the fastest destination clock period)
        // ---------------------------------------------------------------
     for (test_idx = 0; test_idx < 10; test_idx = test_idx + 1) begin        //Generates ten short reset pulses.
      #(rand_range(15) + 5);           //Waits a random interval.
            async_rst_n = 1'b0;
            #1; // Generates a one-nanosecond reset pulse.The shortest clock period is 3 ns, so this tests an assertion shorter than one complete destination clock period.
            async_rst_n = 1'b1;
        end
 
        #200;
 
        // ---------------------------------------------------------------
        // Phase 3: Rapid back-to-back reassertion bursts (stress test for
        // the deassert-checker's abort/restart logic)
        // ---------------------------------------------------------------
     for (test_idx = 0; test_idx < 8; test_idx = test_idx + 1) begin        //Performs eight rapid reset bursts.Asserts, releases, reasserts and releases reset.
            async_rst_n = 1'b0;
            #2;
            async_rst_n = 1'b1;
            #2;
            async_rst_n = 1'b0;
            #2;
            async_rst_n = 1'b1;
            #(rand_range(10) + 1);
        end
 
        #200;
 
        // ---------------------------------------------------------------
        // Phase 4: Final clean reset/release, then settle
        // ---------------------------------------------------------------
     //Applies one final reset pulse.
        async_rst_n = 1'b0;
        #100;
        async_rst_n = 1'b1;
 
        // Allow slowest domain (PERIOD_C, 2 stages) plenty of margin to
        // finish its final synchronization and checker to complete
        #500;
 
        // ---------------------------------------------------------------
        // Final report
        // ---------------------------------------------------------------
        $display("=====================================================");
        $display(" Reset Synchronizer Testbench - Complete");
        $display(" Total checks performed : %0d", check_count);
        $display(" Total errors detected  : %0d", error_count);
        if (error_count == 0) begin
            $display(" RESULT: PASS");
        end else begin
            $display(" RESULT: FAIL");
        end
        $display("=====================================================");
        $finish;
    end
 
endmodule
