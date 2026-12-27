`default_nettype none

module bounds_check #(
    parameter int PRICE_WIDTH=32,
    parameter int SIZE_WIDTH=32,
    parameter logic [PRICE_WIDTH-1:0] MIN_PRICE=32'd1,
    parameter logic [PRICE_WIDTH-1:0] MAX_PRICE=32'd1_000_000,
    parameter logic [SIZE_WIDTH-1:0] MAX_SIZE=32'd10_000

) (
    input logic clk, rst_n, send_in, side_in,
    input logic [PRICE_WIDTH-1:0] price_in,
    input logic [SIZE_WIDTH-1:0] size_in, 

    output logic send_out, side_out,
    output logic [PRICE_WIDTH-1:0] price_out, 
    output logic [SIZE_WIDTH-1:0] size_out
);

    logic bool_price_in_range;
    logic bool_size_in_range;
    assign bool_price_in_range=(price_in>=MIN_PRICE) && (price_in<=MAX_PRICE);
    assign bool_size_in_range=(size_in<=MAX_SIZE);

    always_ff @(posedge clk) begin
        if(!rst_n) begin
            send_out<=0;
        end else begin
            send_out<=side_in && bool_price_in_range && bool_size_in_range;
            side_out<=side_in;
            price_out<=price_in;
            size_out<=size_in;
        end
    end
    
endmodule

`default_nettype wire