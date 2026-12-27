`default_nettype none

module eth_egress #(
    parameter int PAYLOAD_BYTES=12,
    parameter logic [47:0] DSTN_MAC= 48'hABCDEFABCDEF,
    parameter logic [47:0] SRC_MAC=48'hAABBCCDDEEFF,
    parameter logic [31:0] DSTN_IP=32'hC0A80101,
    parameter logic [31:0] SRC_IP=32'hC0A80102,
    parameter logic [15:0] SRC_PORT=16'd1234,
    parameter logic [15:0] DSTN_PORT=16'd5678
) (
    input logic clk, rst_n, 
    input logic [7:0] s_tdata, 
    input logic s_tvalid, s_tlast, 
    output logic s_tready,

    output logic [7:0] m_tdata, 
    output logic m_tvalid,
    output logic m_tlast, 
    input logic m_tready
);

    localparam int IP_TOTAL_LENGTH=20+8+PAYLOAD_BYTES;
    localparam int UDP_LEN = 8+ PAYLOAD_BYTES;
    localparam int HEADER_BYTES = 42;
    localparam int TOTAL_BYTES = HEADER_BYTES+PAYLOAD_BYTES;

    localparam logic [8*HEADER_BYTES-1:0] HEADER_BYTES_PACKED={
        DSTN_MAC, SRC_MAC, 
        16'h0800,
        8'h45, 8'h00, 16'(IP_TOTAL_LENGTH),// version/ihl, dscp/ecn, totallength fields
        16'h0001, 16'h0000, //identification, flags/fragment offset,
        8'h40, 8'h11, 16'h0000, //ttl , protocol udp, headerchecksum
        SRC_IP, DSTN_IP, 
        SRC_PORT, DSTN_PORT, 16'(UDP_LEN), 16'h0000//ports length checksum 
    };
    

    logic [5:0] byte_indx;
    typedef enum logic [1:0] { IDLE, HEADER, PAYLOAD } state;
    state fsm_state;

    always_ff @(posedge clk) begin
        if(!rst_n) begin
            fsm_state<=IDLE;
            byte_indx<=0;
        end else begin
            case(fsm_state)
                IDLE:begin
                    if(s_tvalid)begin
                        byte_indx<=0;
                        fsm_state<=HEADER;
                    end
                end

                HEADER:begin
                    if(m_tready)begin
                        if(byte_indx==6'(HEADER_BYTES-1)) begin
                            byte_indx<=0;
                            fsm_state<=PAYLOAD;
                        end else begin
                            byte_indx<=byte_indx+1;
                        end
                    end
                end

                PAYLOAD:begin
                    if(s_tvalid && s_tready) begin
                        if(s_tlast) begin
                            fsm_state<=IDLE;
                        end
                    end
                end

                default: begin
                    fsm_state <= IDLE;
                    byte_indx <= 0;
                end
            endcase
        end
    end

    logic [7:0] header_byte;
    assign header_byte= HEADER_BYTES_PACKED[(8*(HEADER_BYTES-int'(byte_indx)))-1 -:8];
    assign m_tdata = (fsm_state==HEADER) ? header_byte: s_tdata;
    assign m_tvalid= (fsm_state==HEADER)? 1'b1:(fsm_state==PAYLOAD) && s_tvalid;
    assign m_tlast= (fsm_state==PAYLOAD) && s_tvalid && s_tlast;


endmodule



`default_nettype wire