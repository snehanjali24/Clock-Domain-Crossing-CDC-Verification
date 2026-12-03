`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 19.07.2026 14:34:33
// Design Name: 
// Module Name: pulse_sync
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
 
module pulse_sync (
    // Source domain
    input  wire src_clk,
    input  wire src_rst_n,
    input  wire src_pulse,   // single-cycle pulse request, ignored while src_busy=1
    output wire src_busy,    //Indicates whether a previous event is still being transferred.
 
    // Destination domain
    input  wire dst_clk,
    input  wire dst_rst_n,
    output wire dst_pulse    // single dst_clk-cycle pulse output
);
 
    // -------------------------------------------------------------------
    // Source domain: toggle flip-flop
    // -------------------------------------------------------------------
    reg toggle_src;      //Declares the source toggle register. stores event state
 
    always @(posedge src_clk or negedge src_rst_n) begin
        if (!src_rst_n)
            toggle_src <= 1'b0;           //Resets the toggle state to zero.
     else if (src_pulse && !src_busy)          //Accepts a new source event when src_pulse is high  & src_busy is low.
            toggle_src <= ~toggle_src;        //Inverts the source toggle.
    end
 
    // -------------------------------------------------------------------
    // Forward path: src -> dst  (2FF synchronizer, safe: single toggling bit)
    // -------------------------------------------------------------------
    wire toggle_dst_sync;
 
    sync_2ff #(
        .WIDTH       (1),
        .RESET_VALUE (0)
    ) u_sync_fwd (                    //Transfers the source toggle through the two-flop synchronizer into the destination domain.
        .clk      (dst_clk),
        .rst_n    (dst_rst_n),
        .async_in (toggle_src),
        .sync_out (toggle_dst_sync)
    );
 
    // Edge detector in destination domain -> single-cycle dst_pulse
    reg toggle_dst_sync_d;        //Stores the previous synchronized toggle value.
 
 always @(posedge dst_clk or negedge dst_rst_n) begin     //Sequential block operating in the destination domai
        if (!dst_rst_n)
            toggle_dst_sync_d <= 1'b0;       //Resets the delayed toggle register.
        else
            toggle_dst_sync_d <= toggle_dst_sync;          //Stores the previous synchronized value
    end
 
    assign dst_pulse = toggle_dst_sync ^ toggle_dst_sync_d;   //Generates a destination pulse when the synchronized toggle changes.This is the event detection logic.
 
    // -------------------------------------------------------------------
    // Return path: dst -> src (2FF synchronizer) so the source domain
    // knows when the destination domain has registered the toggle.
    // -------------------------------------------------------------------
    wire toggle_ack_src;    //Declares the acknowledgment signal synchronized back into the source domain.

 //Instantiates another two-flop synchronizer.
    sync_2ff #(
        .WIDTH       (1),
        .RESET_VALUE (0)
    ) u_sync_ret (                //Defines the return-path instance.
        .clk      (src_clk),
        .rst_n    (src_rst_n),
        .async_in (toggle_dst_sync),
        .sync_out (toggle_ack_src)
    );
 
    // Busy while the toggle we generated has not yet been acknowledged
 assign src_busy = (toggle_src != toggle_ack_src);      //If the source toggle and returned acknowledgment are different, the event has not yet completed its round trip.
       
endmodule
