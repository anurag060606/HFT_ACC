`default_nettype none

module path_A_e2e_top 
    import itch_package::*;
#(
    parameter int NUM_SYMBOLS = 4,
    parameter int NUM_LEVELS=2000,
    parameter int PRICE_WIDTH=32,
    parameter int SIZE_WIDTH=32,
    parameter int ORDER_ID_WIDTH=64, //huhuhuh?
    parameter int P_MIN[NUM_SYMBOLS]='{9000,9000,9000,9000},
    parameter int P_MAX[NUM_SYMBOLS]='{11000, 11000, 11000,11000}, 
    parameter int IMBALANCE_THRESHOLD = 300,
    parameter logic [PRICE_WIDTH-1:0] MIN_PRICE=32'd1,
    parameter logic [PRICE_WIDTH-1:0] MAX_PRICE=32'd1_000_0000,
    parameter logic [SIZE_WIDTH-1:0] MAX_SIZE = 32'd10_000,
    parameter logic [SIZE_WIDTH-1:0] PROPOSED_SIZE= 32'd100
)
(
    input clk, rst_n,
    input logic [7:0] s_tdata, 
    input logic s_tvalid, s_tlast, 
    output logic s_tready,

    output logic [7:0] m_tdata,
    output logic m_tvalid, m_tlast, 
    input logic m_tready, 

    output logic fifo_full_latched    
);

    itch_msg_t parsed_msg;

    ethernet_parser_top ethernet_parser_top_mod (
        .clk(clk), 
        .rst_n(rst_n), 
        .s_tdata(s_tdata),
        .s_tvalid(s_tvalid), 
        .s_tlast(s_tlast), 
        .s_tready(s_tready),
        .msg_out(parsed_msg), 
        .fifo_full_latched(fifo_full_latched) 
    );

    logic book_ready;
    logic [PRICE_WIDTH-1:0] best_ask [NUM_SYMBOLS];
    logic [PRICE_WIDTH-1:0] best_bid [NUM_SYMBOLS];
    logic [SIZE_WIDTH-1:0] best_ask_size [NUM_SYMBOLS];
    logic [SIZE_WIDTH-1:0] best_bid_size [NUM_SYMBOLS];
    logic best_bid_valid [NUM_SYMBOLS];
    logic best_ask_valid [NUM_SYMBOLS];




    orderbooks #(
        .NUM_SYMBOLS(NUM_SYMBOLS),
        .NUM_LEVELS(NUM_LEVELS),
        .PRICE_WIDTH(PRICE_WIDTH),
        .SIZE_WIDTH(SIZE_WIDTH),
        .ORDER_ID_WIDTH(ORDER_ID_WIDTH),
        .P_MIN(P_MIN),
        .P_MAX(P_MAX)
    ) orderbooks_mod (
        .clk(clk),
        .rst_n(rst_n),
        .msg_in(parsed_msg),
        .ready(book_ready),
        .best_bid(best_bid),
        .best_ask(best_ask),
        .best_bid_valid(best_bid_valid),
        .best_ask_valid(best_ask_valid),
        .best_ask_size(best_ask_size),
        .best_bid_size(best_bid_size)
    );
    logic approved_out [NUM_SYMBOLS];
    logic approved_side [NUM_SYMBOLS];
    logic [PRICE_WIDTH-1:0] approved_price [NUM_SYMBOLS];
    logic [SIZE_WIDTH-1:0] approved_size [NUM_SYMBOLS];


    trading_logic_top_A #(
        .NUM_SYMBOLS(NUM_SYMBOLS),
        .PRICE_WIDTH(PRICE_WIDTH),
        .SIZE_WIDTH(SIZE_WIDTH),
        .IMBALANCE_THRESHOLD(IMBALANCE_THRESHOLD),
        .MIN_PRICE(MIN_PRICE),
        .MAX_PRICE(MAX_PRICE),
        .MAX_SIZE(MAX_SIZE),
        .HARDCODED_SIZE(PROPOSED_SIZE)
    )trading_logic_top_A_module (
        .clk(clk),
        .rst_n(rst_n),
        .best_bid(best_bid),
        .best_bid_valid(best_bid_valid),
        .best_bid_size(best_bid_size),
        .best_ask(best_ask),
        .best_ask_valid(best_ask_valid),
        .best_ask_size(best_ask_size),
        .approved_out(approved_out),
        .approved_side(approved_side),
        .approved_price(approved_price),
        .approved_size(approved_size)
    );

    egress_top_path_A #(
        .NUM_SYMBOLS(NUM_SYMBOLS),
        .PRICE_WIDTH(PRICE_WIDTH),
        .SYMBOL_WIDTH(16),
        .SIZE_WIDTH(SIZE_WIDTH)
    )egress_top_path_A_module(        
        .clk(clk),
        .rst_n(rst_n),
        .approved_fire(approved_out),
        .approved_side(approved_side),
        .approved_price(approved_price),
        .approved_size (approved_size),
        .m_tdata(m_tdata),
        .m_tvalid(m_tvalid),
        .m_tlast(m_tlast),
        .m_tready(m_tready)
    );
    
endmodule

`default_nettype wire