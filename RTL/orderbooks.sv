`default_nettype none

module orderbooks
    import itch_package::*;
 #(
    parameter int NUM_SYMBOLS=4,
    parameter int NUM_LEVELS= 2000,
    parameter int PRICE_WIDTH = 32,
    parameter int SIZE_WIDTH=32,
    parameter int ORDER_ID_WIDTH=64,
    parameter int P_MIN[NUM_SYMBOLS]='{9000,9000,9000,9000},
    parameter int P_MAX[NUM_SYMBOLS]='{11000,11000,11000,11000}   
) 
(     
    input logic clk, rst_n, 
    input itch_msg_t msg_in, 
    output logic ready, 

    output logic [PRICE_WIDTH-1:0] best_bid [NUM_SYMBOLS],
    output logic [PRICE_WIDTH-1:0] best_ask [NUM_SYMBOLS],
    output logic best_bid_valid [NUM_SYMBOLS], 
    output logic best_ask_valid [NUM_SYMBOLS],
    output logic [SIZE_WIDTH-1:0] best_ask_size [NUM_SYMBOLS], 
    output logic [SIZE_WIDTH-1:0] best_bid_size [NUM_SYMBOLS]
);

    logic [NUM_SYMBOLS-1:0] symbol_start;
    logic [NUM_SYMBOLS-1:0] symbol_busy;
    logic [NUM_SYMBOLS-1:0] symbol_done;

    genvar i;
    generate
        for(i=0;i<NUM_SYMBOLS;i++)begin : gen_orderbooks
            assign symbol_start[i]=msg_in.valid && (msg_in.symbol_id==i) && !symbol_busy[i];

            orderbook_wrapper #(
                .NUM_INDICES(NUM_LEVELS), 
                .PRICE_WIDTH(PRICE_WIDTH), 
                .SIZE_WIDTH(SIZE_WIDTH), 
                .ORDER_ID_WIDTH(ORDER_ID_WIDTH), 
                .P_MIN(P_MIN[i]), 
                .P_MAX(P_MAX[i]), 
            )orderbook_wrapper_module(
                .clk(clk), 
                .rst_n(rst_n), 
                .start(symbol_start[i]), 
                .msg_in(msg_in),
                .busy(symbol_busy[i]), 
                .done(symbol_done[i]),
                .best_bid(best_bid[i]), 
                .best_ask(best_ask[i]), 
                .best_ask_size(best_ask_size[i]),
                .best_bid_size(best_bid_size[i]), 
                .best_ask_valid(best_ask_valid[i]),
                .best_bid_valid(best_bid_valid[i])
            );
        end
    endgenerate

    always_comb begin
        ready=1'b1;
        for(int i =0;i<NUM_SYMBOLS;i++) begin
            if(msg_in.valid && (int'(msg_in.symbol_id) ==i) && symbol_busy[i])
                ready=1'b0;
        end        
    end
    
endmodule

`default_nettype wire