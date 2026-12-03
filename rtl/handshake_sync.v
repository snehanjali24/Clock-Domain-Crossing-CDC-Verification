`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 19.07.2026 15:10:54
// Design Name: 
// Module Name: handshake_sync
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


module handshake_sync #(
    parameter DATA_WIDTH = 8
)(
    // ------------------------- Source Domain --------------------------
    input  wire                  src_clk,
    input  wire                  src_rst_n,
    input  wire                  src_valid,
    input  wire [DATA_WIDTH-1:0] src_data,
    output wire                  src_busy,
    output wire                  src_ready,
 
    // ---------------------- Destination Domain -------------------------
    input  wire                  dst_clk,
    input  wire                  dst_rst_n,
    output reg                   dst_valid,
    output reg  [DATA_WIDTH-1:0] dst_data    //Holds the transferred data in the destination domain.
);
 
    //=================================================================
    // SOURCE DOMAIN
    //=================================================================
    reg                  req_toggle;   // Request toggle generated in the source domain.
    reg [DATA_WIDTH-1:0] data_hold;    // held stable for entire busy window
    reg                  busy;
 
    // 2-flop synchronizer: ack_toggle (destination domain) -> source domain
    reg ack_sync_meta, ack_sync;        //Two registers used to synchronize the acknowledgment toggle into the source domain.
    always @(posedge src_clk or negedge src_rst_n) begin
        if (!src_rst_n) begin
            ack_sync_meta <= 1'b0;        //Resets the first acknowledgment synchronizer stage.
            ack_sync      <= 1'b0;        //Resets the second acknowledgment synchronizer stage.
        end else begin
            ack_sync_meta <= ack_toggle;        //Captures the destination acknowledgment in the first stage.
            ack_sync      <= ack_sync_meta;        //Transfers the first-stage value into the second stage.
        end
    end
 
    // Request / busy control (accept new send OR detect completion,
    // never both in the same cycle -- mutually exclusive by construction)
    always @(posedge src_clk or negedge src_rst_n) begin
        if (!src_rst_n) begin
            req_toggle <= 1'b0;
            data_hold  <= {DATA_WIDTH{1'b0}};    //Clears the stored data bus.
            busy       <= 1'b0;        //Initializes the source as not busy.
        end else if (src_valid && !busy) begin        //Checks whether the source is requesting a transfer and no previous transaction is in progress.
            data_hold  <= src_data;    //Captures the input data into the holding register.
            req_toggle <= ~req_toggle;    //Toggles the request signal.
            busy       <= 1'b1;    //Marks the source as busy.
        end else if (busy && (ack_sync == req_toggle)) begin    //Checks whether a transaction is outstanding and the synchronized acknowledgment matches the request toggle.
            busy <= 1'b0;    //Clears busy and allows another transaction.
        end
    end
 
    assign src_busy  = busy;    //Connects the internal busy register to the output port.
    assign src_ready = ~busy;    //Generates ready as the inverse of busy.
 
    //=================================================================
    // DESTINATION DOMAIN
    //=================================================================
    reg req_sync_meta, req_sync, req_sync_prev;
    reg ack_toggle;    //Destination acknowledgment toggle.
 
    // 2-flop synchronizer: req_toggle (source domain) -> destination domain
    always @(posedge dst_clk or negedge dst_rst_n) begin
        if (!dst_rst_n) begin
            req_sync_meta <= 1'b0;    //Resets the first request synchronizer stage.
            req_sync      <= 1'b0;    //Resets the second stage.
        end else begin
            req_sync_meta <= req_toggle;    //Captures the source request toggle into the first destination stage
            req_sync      <= req_sync_meta;    //Captures the first stage into the second stage.
        end
    end
 
    // Edge (toggle-change) detector on the ALREADY-SYNCHRONIZED signal
    // (no metastability risk here: req_sync is a clean, synchronized value)
    always @(posedge dst_clk or negedge dst_rst_n) begin
        if (!dst_rst_n)
            req_sync_prev <= 1'b0;    //Initializes the previous request value.
        else
            req_sync_prev <= req_sync;    //Stores the previous synchronized request value.
    end
 
    wire req_edge = (req_sync != req_sync_prev);    //Stores the previous synchronized request value.If they differ, a new request has arrived.
 
    // Data capture, valid-pulse generation, and acknowledge
    always @(posedge dst_clk or negedge dst_rst_n) begin
        if (!dst_rst_n) begin
            dst_valid  <= 1'b0;    //Clears the destination valid signal.
            dst_data   <= {DATA_WIDTH{1'b0}};    //Clears the destination data register.
            ack_toggle <= 1'b0;    //Initializes the acknowledgment toggle.
        end else if (req_edge) begin    //Checks whether a new synchronized request has arrived.
            dst_data   <= data_hold;    //Captures the stable source holding register into the destination register.
            dst_valid  <= 1'b1;    //Indicates that new destination data is available.
            ack_toggle <= ~ack_toggle;    //This informs the source that the destination has accepted the request.
        end else begin
            dst_valid  <= 1'b0;    //Clears the valid signal.
        end
    end
 
endmodule
