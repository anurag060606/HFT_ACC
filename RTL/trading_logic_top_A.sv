//the simplest trading logic is the signal engine_ risk_check pair one 
//this top module is also implementing only that right now not the covariance strategy 

`default_nettype none

module trading_logic_top_A #(
    parameter int NUM_SYMBOLS=4,
    parameter int PRICE_WIDTH=32,
    parameter int SIZE_WIDTH=32,
    parameter int IMBALANCE_THRESHOLD=300, 
    parameter logic [PRICE_WIDTH-1:0] MIN_PRICE=32'd1,
    parameter logic [PRICE_WIDTH-1:0] MAX_PRICE=32'd1_000_000,
    parameter logic [SIZE_WIDTH-1:0] MAX_SIZE=32'd10_000,
    parameter logic [SIZE_WIDTH-1:0] HARDCODED_SIZE=32'd100
) (
    input logic clk, rst_n, 

    input logic [PRICE_WIDTH-1:0] best_bid [NUM_SYMBOLS],
    input logic best_bid_valid [NUM_SYMBOLS],
    input logic [SIZE_WIDTH-1:0] best_bid_size [NUM_SYMBOLS],
    input logic [PRICE_WIDTH-1:0] best_ask [NUM_SYMBOLS],
    input logic best_ask_valid [NUM_SYMBOLS],
    input logic [SIZE_WIDTH-1:0] best_ask_size [NUM_SYMBOLS],

    output logic approved_out [NUM_SYMBOLS], 
    output logic approved_side [NUM_SYMBOLS], 
    output [PRICE_WIDTH-1:0] approved_price [NUM_SYMBOLS],
    output [SIZE_WIDTH-1:0] approved_size [NUM_SYMBOLS] 
);

    genvar i;

    generate
        for(i=0; i<NUM_SYMBOLS;i++)begin: genTops
            logic signal_fire, signal_side;
            logic [PRICE_WIDTH-1:0] signal_price;

        imbalance #(
            .PRICE_WIDTH(32), 
            .SIZE_WIDTH(32), 
            .THRESHOLD(300) 

        ) imbalance_mod(
            .clk(clk), 
            .rst_n(rst_n), 
            .bid_size(best_bid_size[i]), 
            .ask_size(best_ask_size[i]), 
            .best_bid(best_bid[i]),
            .best_ask(best_ask[i]), 
            .best_bid_valid(best_bid_valid[i]), 
            .best_ask_valid(best_ask_valid[i]),

            .send_out(signal_fire), 
            .side_out(signal_side), 
            .send_out_price(signal_price)
        );

        bounds_check #(
            .PRICE_WIDTH(32), 
            .SIZE_WIDTH(32), 
            .MIN_PRICE(1), 
            .MAX_PRICE(1_000_000), 
            .MAX_SIZE(300)
        ) bounds_check_mod(
            .clk(clk), 
            .rst_n(rst_n), 
            .send_in(signal_fire), 
            .side_in(signal_side),
            .price_in(signal_price), 
            .size_in(HARDCODED_SIZE), 

            .send_out(approved_out[i]),
            .side_out(approved_side[i]), 
            .price_out(approved_price[i]),
            .size_out(approved_size[i])

        );



        end
    endgenerate
    
endmodule


`default_nettype wire