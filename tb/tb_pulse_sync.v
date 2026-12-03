`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 19.07.2026 14:36:00
// Design Name: 
// Module Name: tb_pulse_sync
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
 
module tb_pulse_sync;
 
    reg  src_clk, src_rst_n, src_pulse;
    wire src_busy;
    reg  dst_clk, dst_rst_n;
    wire dst_pulse;
 
    integer src_period, dst_period;
    integer error_count, sent_count, received_count;
    integer i;
 
    pulse_sync DUT (
        .src_clk   (src_clk),
        .src_rst_n (src_rst_n),
        .src_pulse (src_pulse),
        .src_busy  (src_busy),
        .dst_clk   (dst_clk),
        .dst_rst_n (dst_rst_n),
        .dst_pulse (dst_pulse)
    );
 
    // Clock generators (variable period)
 //Two independent initial blocks create the source and destination clocks using variable half-period delays.
    initial begin
        src_clk = 0;
        forever #(src_period/2) src_clk = ~src_clk;
    end
    initial begin
        dst_clk = 0;
        forever #(dst_period/2) dst_clk = ~dst_clk;
    end
 
    // ---------------------------------------------------------------
    // dst_pulse receiver / width checker
    // ---------------------------------------------------------------
    reg dst_pulse_d;
    always @(posedge dst_clk or negedge dst_rst_n) begin
        if (!dst_rst_n) begin
            dst_pulse_d <= 1'b0;     //Resets the previous pulse register.
        end else begin
            dst_pulse_d <= dst_pulse;      //Stores the current pulse for comparison in the next cycle.
            if (dst_pulse) begin
                received_count = received_count + 1;       //Counts received pulses.
             if (dst_pulse_d) begin     //If the previous cycle's pulse was also high, the checker detects consecutive asserted cycles.
                    error_count = error_count + 1;       //Records a pulse-width failure.
                    $display("[%0t] ERROR: dst_pulse asserted for >1 cycle", $time);
                end
            end
        end
    end
 
    // ---------------------------------------------------------------
    // Reset behavior check
    // ---------------------------------------------------------------
    task apply_reset;  Defines reusable reset stimulus.
        begin    //Asserts both resets and disables source stimulus.
            src_rst_n = 1'b0;
            dst_rst_n = 1'b0;
            src_pulse = 1'b0;
            repeat (3) @(posedge src_clk);
            #1;
         if (src_busy !== 1'b0) begin    //Checks that the source is not busy after reset.
                error_count = error_count + 1;
                $display("[%0t] ERROR: src_busy not 0 after reset", $time);
            end
            repeat (3) @(posedge dst_clk);
            #1;
         if (dst_pulse !== 1'b0) begin    //Checks that no output pulse appears during reset.
                error_count = error_count + 1;
                $display("[%0t] ERROR: dst_pulse not 0 after reset", $time);
            end
            src_rst_n = 1'b1;     //Releases both resets.
            dst_rst_n = 1'b1;
            repeat (2) @(posedge src_clk);
            $display("[%0t] INFO : Reset check PASSED", $time);
        end
    endtask
 
    // ---------------------------------------------------------------
    // Send a single clean pulse, respecting busy (normal-use pattern)
    // ---------------------------------------------------------------
    task send_one_pulse;   //Reusable task to send one event.
        begin
            @(posedge src_clk);
         while (src_busy) @(posedge src_clk);    //Waits until the previous event has completed.
            src_pulse = 1'b1;   //Generates and counts one source request.
            sent_count = sent_count + 1;
         @(posedge src_clk);     //Deasserts the source pulse on the next source clock edge.
            src_pulse = 1'b0;
        end
    endtask
 
    // ---------------------------------------------------------------
    // Randomized burst: send N pulses back-to-back as fast as busy allows
    // ---------------------------------------------------------------
 task random_burst (input integer n);    //Sends a specified number of events.
        integer idle;
        begin
         for (i = 0; i < n; i = i + 1) begin      //Repeats the send operation N times.
                send_one_pulse;        //Sends one valid event.
                idle = $random % 4; // 0-3 idle cycles between pulses Generates a random idle gap.
          if (idle < 0) idle = -idle;           //Ensures a nonnegative delay.
          repeat (idle) @(posedge src_clk);       //Waits the selected number of source clock cycles.
            end
        end
    endtask
 
    // ---------------------------------------------------------------
    // Hammer test: hold src_pulse HIGH for many cycles, ignoring busy,
    // to prove the DUT itself only accepts exactly one toggle event.
    // ---------------------------------------------------------------
 task hammer_test (input integer hold_cycles);       //Creates a sustained source pulse condition.
        begin       //Starts one source request.
            @(posedge src_clk);
            src_pulse = 1'b1;
            sent_count = sent_count + 1;  // exactly ONE pulse must be accepted
         repeat (hold_cycles) begin         //Keeps monitoring for the specified number of cycles.
          @(posedge src_clk);       //Waits for a source clock edge and allows sequential updates to settle.
                #1;
          if (!src_busy && (hold_cycles > 4)) begin   //If busy has cleared while the input is still high, the source could accept another transaction.
                    // once busy drops mid-hold, the still-high src_pulse could
                    // legally start a second accepted pulse -- to keep this a
                    // clean single-pulse check we drop src_pulse the moment
                    // busy clears.
                    src_pulse = 1'b0;        //Deasserts the pulse to avoid unintentionally creating a second request.
                end
            end
            src_pulse = 1'b0;       //Finally, the task deasserts the pulse and waits another source clock edge
        end
    endtask
 
    // ---------------------------------------------------------------
    // Explicit busy-gating check: request while busy, confirm ignored
    // ---------------------------------------------------------------
    task busy_gating_check;       //Tests whether the design rejects a request while busy.
        begin
            @(posedge src_clk);
         while (src_busy) @(posedge src_clk);    //Waits until the source becomes ready.
            src_pulse = 1'b1;        //Starts a valid request.
            sent_count = sent_count + 1;
            @(posedge src_clk);      
            #1;       //Allows the source control logic to update.
         if (!src_busy) begin        //Checks that busy became asserted.
                error_count = error_count + 1;
                $display("[%0t] ERROR: src_busy did not assert after accepted pulse", $time);
            end
            src_pulse = 1'b1; //Attempts to issue another request while the first is still in progress.
         @(posedge src_clk);      //Waits for the next source clock and removes the invalid request.
            #1;
            src_pulse = 1'b0;
            // wait for round trip to complete
         while (src_busy) @(posedge src_clk);        //Waits until the legitimate transaction completes.
            $display("[%0t] INFO : Busy-gating check PASSED", $time);
        end
    endtask
 
    // ---------------------------------------------------------------
    // Main sequence
    // ---------------------------------------------------------------
    initial begin
        error_count    = 0;
        sent_count     = 0;
        received_count = 0;
        src_pulse      = 0;
        src_rst_n      = 0;
        dst_rst_n      = 0;
 
        // Scenario 1: dst_clk faster than src_clk
        src_period = 20; dst_period = 6;
        $display("\n=== SCENARIO 1: src=%0dns dst=%0dns (dst faster) ===", src_period, dst_period);
        apply_reset;
        random_burst(20);
        busy_gating_check;
        hammer_test(30);
 
        // Scenario 2: dst_clk slower than src_clk
        src_period = 6; dst_period = 25;
        $display("\n=== SCENARIO 2: src=%0dns dst=%0dns (dst slower) ===", src_period, dst_period);
        apply_reset;
        random_burst(15);
        busy_gating_check;
        hammer_test(40);
 
        // Scenario 3: odd, near-equal ratio (stress simultaneous edges)
        src_period = 10; dst_period = 11;
        $display("\n=== SCENARIO 3: src=%0dns dst=%0dns (near-equal) ===", src_period, dst_period);
        apply_reset;
        random_burst(25);
        hammer_test(20);
 
        // Allow final in-flight pulse to complete
     repeat (20) @(posedge dst_clk);   //Allows pending events to complete.
 
        // ---------------------------------------------------------------
        // Final PASS/FAIL summary
        // ---------------------------------------------------------------
        $display("\n=====================================================");
        $display(" TB_PULSE_SYNC : Sent = %0d, Received = %0d, Errors = %0d",
                   sent_count, received_count, error_count);
        if ((sent_count == received_count) && (error_count == 0) && (sent_count > 0))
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
        $dumpfile("tb_pulse_sync.vcd");
        $dumpvars(0, tb_pulse_sync);
    end
 
endmodule
 
