`default_nettype none

//this module packs the symbol, price, 
//format is 12 bytes 
//0th byte for message type
//1,2 bytes for symbol_id
//3rd byte for side 
//4,5,6,7 bytes for price
//8,9,10,11 bytes for size

module out_order_serializer #(
    parameter int PRICE_WIDTH=32,
    parameter int SIZE_WIDTH=32, 
    parameter int SYMBOL_WIDTH=16
) (
    input logic clk, rst_n, start, 
    input logic [SYMBOL_WIDTH-1:0] symbol_id, 
    input logic side, 
    input logic [PRICE_WIDTH-1:0] price, 
    input logic [SIZE_WIDTH-1:0] size, 

    output logic busy, 

    output logic [7:0] m_tdata, 
    output logic m_tvalid, 
    output logic m_tlast, 
    input logic m_tready
);

    localparam MSG_BYTES = 12;  
    typedef enum logic[2:0] { IDLE, LOAD, OUT } states;
    states fsm_state;
    logic[3:0] byte_indx;

    logic [8*MSG_BYTES-1:0] shift_reg;

    always_ff @( clk ) begin 
        if(!rst_n) begin
            fsm_state<=IDLE;
            busy<=0;
        end else begin
            case(fsm_state)

                IDLE: begin
                    busy<=1;
                    if(start) begin
                        shift_reg<={8'hF, symbol_id, 7'b0, side, price, size};
                        byte_indx<=0;
                        busy<=1;
                        fsm_state<=OUT;
                    end
                end

                OUT:begin
                    if(m_tvalid && m_tready) begin
                        if(byte_indx==MSG_BYTES-1)begin
                            fsm_state<=IDLE;
                        end else begin
                            shift_reg<=shift_reg<<8;
                            byte_indx<=byte_indx+1;
                        end
                    end
                end
                default: fsm_state<=IDLE;
            endcase
        end
    end

    assign m_tvalid=(fsm_state==OUT);
    assign m_tdata = shift_reg[8*MSG_BYTES-1-:8];
    assign m_tlast=(fsm_state==OUT) && (byte_indx==MSG_BYTES-1);

endmodule

`default_nettype wire