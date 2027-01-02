`default_nettype none

module min_cov_acc_top 
import itch_package::*;
#(
    parameter PERIOD=100_000,
    parameter FILL_UP=64, 
    parameter BPC=2
)
(
    input logic clk, rst_n, 

    input logic [30:0] capital,

    input logic s_tvalid, s_tlast, 
    output logic  s_tready,
    input logic [7:0] s_tdata,

    output logic m_tvalid, m_tlast,
    input logic m_tready,
    output logic [7:0] m_tdata,

    output logic eth_in_fifo_full, 
    output logic msg_dropped,
    output logic cycle_done, 
    output logic solved, 
    output logic [2:0] solver_error
    

);
    localparam int NUM_SYMBOLS=4;

    //parser to book
    itch_package msg;
    logic book_ready;

    //book to strat
    logic [31:0] best_bid[NUM_SYMBOLS], best_ask[NUM_SYMBOLS];
    logic best_bid_valid[NUM_SYMBOLS], best_ask_valid[NUM_SYMBOLS];
    logic [31:0] best_bid_size [NUM_SYMBOLS], best_ask_size[NUM_SYMBOLS];

    //strat to egress
    logic approved_fire [NUM_SYMBOLS];
    logic approved_side [NUM_SYMBOLS];
    logic [31:0]approved_price [NUM_SYMBOLS];
    logic [31:0]approved_size [NUM_SYMBOLS];




    ethernet_parser_top #(

    ) u_eth_in 
    (
        .clk(clk), 
        .rst_n(rst_n), 
        .s_tdata(s_tdata), 
        .s_tready(s_tready), 
        .s_tvalid(s_tvalid),
        .s_tlast(s_tlast),
        .msg_out(msg),
        .fifo_full_latched(eth_in_fifo_full)
    );

    //eth_in->orderbooks->strategy 

    orderbooks #(
        .NUM_SYMBOLS(4),
        // .NUM_LEVELS(),
        // .PRICE_WIDTH(),
        // .SIZE_WIDTH(),
        // .ORDER_ID_WIDTH(),
        // .P_MIN (),
        // .P_MAX ()
    ) u_orderbooks (
        .clk             (clk),
        .rst_n           (rst_n),
        .msg_in          (msg),
        .ready           (book_ready),
        .best_bid        (best_bid),
        .best_ask        (best_ask),
        .best_bid_valid  (best_bid_valid),
        .best_ask_valid  (best_ask_valid),
        .best_ask_size   (best_ask_size),
        .best_bid_size   (best_bid_size)
    );

    always_ff @( posedge clk ) begin
        if(!rst_n)
            msg_dropped<=0;
        else if (msg.valid && !book_ready)
            msg_dropped<=1; 
    end
    
    min_cov_strat_top #(
        .PERIOD(PERIOD),
        .FILL_UP(FILL_UP),
        .BPC(BPC)
    ) u_strat(
        .clk(clk),
        .rst_n(rst_n),
        .capital(capital),
        .best_bid(best_bid),
        .best_ask(best_ask),
        .best_bid_valid(best_bid_valid),
        .best_ask_valid(best_ask_valid),
        .approved_fire(approved_fire),
        .approved_size(approved_size),
        .approved_price(approved_price),
        .approved_side(approved_side),
        .cycle_done(cycle_done),
        .solver_error(solver_error),
        .solved(solved)
    );

    egress_top_path_A #(
        .NUM_SYMBOLS(NUM_SYMBOLS)
    ) u_egress (
        .clk(clk),
        .rst_n(rst_n),
        .approved_fire(approved_fire),
        .approved_side(approved_side),
        .approved_price(approved_price),
        .approved_size(approved_size),
        .m_tdata(m_tdata),
        .m_tready(m_tready),
        .m_tlast(m_tlast),
        .m_tvalid(m_tvalid)
    );

endmodule

`default_nettype wire