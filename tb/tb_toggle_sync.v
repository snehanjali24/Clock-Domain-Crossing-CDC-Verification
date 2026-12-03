`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 19.07.2026 14:40:16
// Design Name: 
// Module Name: tb_toggle_sync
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
 
module tb_toggle_sync;
 
    reg  src_clk, dst_clk, dst_rst_n;
    reg  src_toggle;
    wire dst_toggle_sync, dst_pulse;
 
    integer src_period, dst_period;
    integer error_count, toggle_count, pulse_count;
    integer i;
 
    toggle_sync DUT (
        .dst_clk        (dst_clk),
        .dst_rst_n      (dst_rst_n),
        .src_toggle     (src_toggle),
        .dst_toggle_sync(dst_toggle_sync),
        .dst_pulse      (dst_pulse)
    );
 
    initial begin        //Generates the source clock.
        src_clk = 0;
        forever #(src_period/2) src_clk = ~src_clk;
    end
    initial begin          //Generates the destination clock.
        dst_clk = 0;
        forever #(dst_period/2) dst_clk = ~dst_clk;
    end
 
    // Source-domain toggle generator.
    // gen_mode = 0 : disabled
    // gen_mode = 1 : PACED (safe rate) - toggles are spaced at least
    //                min_gap src_clk cycles apart, which respects the
    //                documented safe operating envelope of the module
    //                (destination domain must be able to resolve each
    //                transition before the next one arrives). Used for
    //                the strict "no missing / no duplicated" checks.
    // gen_mode = 2 : STRESS (unpaced, faster than the safe rate) - used
    //                only to demonstrate the documented coalescing
    //                limitation; not checked against an exact count.
 reg [1:0] gen_mode;      //Defines the source generator operating mode.
    integer   gap_counter;        //Counts down the waiting period between events.
    integer   min_gap;             //Defines the minimum event spacing.

 //Initializes the source toggle, disables generation and clears counters.
    initial begin
        src_toggle   = 1'b0;
        gen_mode     = 2'd0;
        toggle_count = 0;
        gap_counter  = 0;
    end
 
 always @(posedge src_clk) begin        //Runs on every source clock edge.
  if (gen_mode == 2'd1) begin       //Enters paced mode.
   if (gap_counter > 0) begin     //If the gap counter is nonzero, it decrements.
                gap_counter <= gap_counter - 1;
            end else begin
                src_toggle   <= ~src_toggle;       //Changes the source toggle state.
                toggle_count <= toggle_count + 1;      //Increments the generated event counter.
             gap_counter  <= min_gap + ($random % 4 < 0 ? -($random % 4) : ($random % 4));    //Loads the minimum gap plus a small randomized adjustment.
            end
  end else if (gen_mode == 2'd2) begin     //Enters stress mode.
   if (($random % 3) == 0) begin       //Randomly decides whether to generate an event.
                src_toggle   <= ~src_toggle;         //Toggles the source state and increments the event count.
                toggle_count <= toggle_count + 1;       //Unlike paced mode, there is no enforced minimum gap.
            end
        end
    end
 
    // dst_pulse counter. A dst_pulse is, by construction, the XOR of two
    // consecutively-sampled synchronized values, so it is inherently 1
    // dst_clk cycle wide for any single transition. Two back-to-back
    // asserted cycles are legitimate if two distinct transitions land on
    // consecutive edges, so we only count events here - no false "width"
    // check is applied.
 always @(posedge dst_clk or negedge dst_rst_n) begin          //Runs on destination clock edges and asynchronous reset assertion.
        if (!dst_rst_n) begin
            pulse_count = pulse_count; // Holds the pulse counter during reset.
        end else begin         //Counts every destination pulse.
            if (dst_pulse)
                pulse_count = pulse_count + 1;
        end
    end
 
    task apply_reset;     //Creates a reusable reset procedure.
        begin         //Asserts destination reset, disables the generator and establishes a known source toggle value.
            dst_rst_n  = 1'b0;       
            gen_mode   = 2'd0;
            // Re-baseline the source-domain toggle to a known value while
            // the destination domain is held in reset, so that the first
            // synchronization after reset release does not appear to be a
            // "new" edge caused merely by asymmetric domain reset timing.
            src_toggle = 1'b0;
            repeat (3) @(posedge dst_clk);
            #1;
         if (dst_toggle_sync !== 1'b0 || dst_pulse !== 1'b0) begin        //Checks that both destination outputs are zero.
                error_count = error_count + 1;
                $display("[%0t] ERROR: DUT outputs not 0 during reset", $time);
            end
         repeat (2) @(posedge dst_clk);        //Waits and releases destination reset.
            dst_rst_n = 1'b1;
            $display("[%0t] INFO : Reset check PASSED", $time);
        end
    endtask
 
    initial begin         //Initializes counters and asserts reset.
        error_count  = 0;
        pulse_count  = 0;
        dst_rst_n    = 0;
 
        // Scenario 1 (PACED/SAFE): dst faster than src
        src_period = 18; dst_period = 5;
        min_gap    = 6;  // >= safe margin given dst_period
        $display("\n=== SCENARIO 1 (paced): src=%0dns dst=%0dns (dst faster) ===", src_period, dst_period);
        apply_reset;       //Applies reset, starts paced generation and runs for 400 destination cycles.
        gen_mode = 2'd1; gap_counter = 2;
        repeat (400) @(posedge dst_clk);
        gen_mode = 2'd0;
        repeat (10) @(posedge dst_clk); // Stops stimulus and waits for the pipeline to drain.
 
        // Scenario 2 (PACED/SAFE): dst slower than src
        src_period = 5; dst_period = 23;
        min_gap    = 8;
        $display("\n=== SCENARIO 2 (paced): src=%0dns dst=%0dns (dst slower) ===", src_period, dst_period);
        apply_reset;
        gen_mode = 2'd1; gap_counter = 2;
     repeat (200) @(posedge dst_clk);          //The test runs for 200 destination cycles.
        gen_mode = 2'd0;
        repeat (10) @(posedge dst_clk); // drain
 
        // Scenario 3 (PACED/SAFE): near-equal / odd-ratio frequencies
        src_period = 9; dst_period = 10;
        min_gap    = 8;
        $display("\n=== SCENARIO 3 (paced): src=%0dns dst=%0dns (near-equal) ===", src_period, dst_period);
        apply_reset;
        gen_mode = 2'd1; gap_counter = 2;
     repeat (300) @(posedge dst_clk);          //The test runs for 300 destination cycles.
        gen_mode = 2'd0;
        repeat (10) @(posedge dst_clk); // drain
 
        // Check strict no-missing / no-duplicated invariant for the
        // paced (within-spec) portion of the test.
     
        #1;     //After draining, the destination synchronized toggle must equal the source toggle.
        if (dst_toggle_sync !== src_toggle) begin
            error_count = error_count + 1;
            $display("[%0t] ERROR: dst_toggle_sync (%b) != src_toggle (%b) after drain",
                       $time, dst_toggle_sync, src_toggle);
        end
     if (toggle_count != pulse_count) begin      //Compares the number of generated events against detected pulses.
            error_count = error_count + 1;
            $display("[%0t] ERROR: paced-mode toggle/pulse mismatch: toggles=%0d pulses=%0d",
                       $time, toggle_count, pulse_count);
        end else begin
            $display("[%0t] INFO : Paced-mode no-missing/no-duplicate check PASSED (%0d/%0d)",
                       $time, toggle_count, pulse_count);
        end
 
        // Scenario 4 (STRESS, informational only): toggle faster than the
        // documented safe rate. This demonstrates the KNOWN limitation that
        // transitions can coalesce (pulse_count < toggle_count) -- it must
        // NEVER show MORE pulses than toggles, and the synchronizer must
        // still CONVERGE to the correct final value after activity stops.
     
        src_period = 10; dst_period = 10;      //Sets equal clock periods
        $display("\n=== SCENARIO 4 (stress/coalescing, informational): src=%0dns dst=%0dns ===",
                   src_period, dst_period);
        apply_reset;
        gen_mode = 2'd2;           //Generates unpaced random source transitions.
        repeat (300) @(posedge dst_clk);
        gen_mode = 2'd0;
        repeat (10) @(posedge dst_clk); // drain
        #1;
     if (pulse_count > toggle_count) begin      //Checks that the destination has not generated more events than the source.
            error_count = error_count + 1;
            $display("[%0t] ERROR: stress-mode pulses (%0d) exceeded toggles (%0d) - phantom pulse!",
                       $time, pulse_count, toggle_count);
        end
     if (dst_toggle_sync !== src_toggle) begin      //Checks that the final destination state converges to the source state after activity stops.
            error_count = error_count + 1;
            $display("[%0t] ERROR: stress-mode failed to converge: dst_toggle_sync(%b) != src_toggle(%b)",
                       $time, dst_toggle_sync, src_toggle);
        end else begin
            $display("[%0t] INFO : Stress-mode converged correctly after drain (toggles=%0d, pulses=%0d, %0d coalesced)",
                       $time, toggle_count, pulse_count, toggle_count - pulse_count);
        end
 
        $display("\n=====================================================");
        $display(" TB_TOGGLE_SYNC : Total Toggles = %0d, Total Pulses = %0d, Errors = %0d",
                   toggle_count, pulse_count, error_count);
        if ((error_count == 0) && (toggle_count > 0))
            $display(" RESULT: *** PASS ***");
        else
            $display(" RESULT: *** FAIL ***");
        $display("=====================================================\n");
 
        $finish;
    end
 
    initial begin
        #500000;
        $display("ERROR: TB TIMEOUT");
        $finish;
    end
 
    initial begin
        $dumpfile("tb_toggle_sync.vcd");
        $dumpvars(0, tb_toggle_sync);
    end
 
endmodule
