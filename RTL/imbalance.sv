//simplistic low fidelity hft microstructure signal 
//not really a hft strat because it only looks at current microscopic state of market order book to generate short term trading signal  instead of observing long term trends
//good enough for first test on fpga
//build fast fail fast ;)

`default_nettype none
module imbalance #(
    parameter int PRICE_WIDTH = 32,
    parameter int SIZE_WIDTH= 32,
    parameter int THRESHOLD=300
) (
    input logic clk, rst_n,
    input logic [SIZE_WIDTH-1:0] bid_size, ask_size,
    input logic [PRICE_WIDTH-1:0] best_bid, best_ask,
    input logic best_bid_valid, best_ask_valid,

    output logic send_out, side_out, //side: buy or sell
    output logic [PRICE_WIDTH-1:0] send_out_price
);
    logic book_valid;
    assign book_valid= best_bid_valid && best_ask_valid; 

    logic signed [SIZE_WIDTH:0] imbalance;
    assign imbalance = $signed({1'b0, bid_size}) - $signed({1'b0, ask_size});

    always_ff @( clk ) begin
        if(!rst_n)begin
            send_out<=0;
        end else begin
            send_out<= book_valid && ((imbalance>(SIZE_WIDTH+1)'(THRESHOLD))||(imbalance<-(SIZE_WIDTH+1)'(THRESHOLD)));
            side_out<=(imbalance>0)?1'b0:1'b1;
            send_out_price<=(imbalance>0)?best_bid : best_ask;
        end
        
    end
    
endmodule
`default_nettype wire;