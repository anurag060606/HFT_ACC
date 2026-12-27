`default_nettype none

module egress_top_path_A #(
    parameter int NUM_SYMBOLS   = 4,
    parameter int PRICE_WIDTH   = 32,
    parameter int SIZE_WIDTH    = 32,
    parameter int SYMBOL_WIDTH  = 16,
    parameter int FIFO_DEPTH=4
) (
    input  logic clk,
    input  logic rst_n,
 
    input  logic approved_fire  [NUM_SYMBOLS],
    input  logic approved_side  [NUM_SYMBOLS],
    input  logic [PRICE_WIDTH-1:0] approved_price [NUM_SYMBOLS],
    input  logic [SIZE_WIDTH-1:0]  approved_size  [NUM_SYMBOLS],
 
    output logic [7:0] m_tdata,
    output logic m_tvalid,
    output logic m_tlast,
    input  logic m_tready
);

    logic grant_valid;
    logic [SYMBOL_WIDTH-1:0]grant_symbol_id;
    logic grant_side;
    logic [PRICE_WIDTH-1:0] grant_price;
    logic [SIZE_WIDTH-1:0] grant_size;
    logic serialiser_start, serialiser_busy;
    logic out_arbiter_overflow_latched [NUM_SYMBOLS];

    out_arbiter #(
        .NUM_SYMBOLS(NUM_SYMBOLS),
        .PRICE_WIDTH(PRICE_WIDTH),
        .SIZE_WIDTH(SIZE_WIDTH),
        .SYMBOL_WIDTH(SYMBOL_WIDTH),
        .FIFO_DEPTH(FIFO_DEPTH)
    ) order_arbiter_module(
        .clk(clk),
        .rst_n(rst_n),
        .approved_out(approved_fire),
        .approved_side(approved_side),
        .approved_price(approved_price),
        .approved_size(approved_size),
        .grant_valid(grant_valid),
        .grant_symbol_id(grant_symbol_id),
        .grant_side(grant_side),
        .grant_price(grant_price),
        .grant_size(grant_size),
        .grant_ack(serialiser_start),
        .overflow_latched(out_arbiter_overflow_latched)
    );

    assign serialiser_start=grant_valid && !serialiser_busy;

    logic [7:0] serialiser_tdata;
    logic serialiser_tvalid, serialiser_tlast, serialiser_tready;

    out_order_serializer #(
        .PRICE_WIDTH(PRICE_WIDTH),
        .SIZE_WIDTH(SIZE_WIDTH),
        .SYMBOL_WIDTH(SYMBOL_WIDTH)
    ) out_order_serializer_module (
        .clk(clk),
        .rst_n(rst_n),
        .start(serialiser_start),
        .symbol_id(grant_symbol_id),
        .side(grant_side),
        .price(grant_price),
        .size(grant_size),
        .busy(serialiser_busy),
        .m_tdata(serialiser_tdata),
        .m_tvalid(serialiser_tvalid),
        .m_tlast(serialiser_tlast),
        .m_tready(serialiser_tready)
    );

    eth_egress #(
        .PAYLOAD_BYTES(12),
        .DSTN_MAC(),
        .SRC_MAC(),
        .DSTN_IP(),
        .SRC_IP(),
        .SRC_PORT(),
        .DSTN_PORT()
    ) eth_egress_module (
        .clk(clk),
        .rst_n(rst_n),
        .s_tdata(serialiser_tdata),
        .s_tlast(serialiser_tlast),
        .s_tvalid(serialiser_tvalid),
        .s_tready(serialiser_tready),
        .m_tdata(m_tdata),
        .m_tvalid(m_tvalid),
        .m_tready(m_tready),
        .m_tlast(m_tlast)
    );


    
endmodule

`default_nettype wire