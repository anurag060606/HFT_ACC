//it is possible that multiple orders are evaluate at the same time
//especially in path a
//so an arbiter to select one of them

`default_nettype none

module symbol_fifos #(
    parameter int PRICE_WIDTH=32,
    parameter int SIZE_WIDTH=32,
    parameter int FIFO_DEPTH=4
) (
    input logic clk, rst_n, 
    input logic in_fire, in_side,
    input logic [PRICE_WIDTH-1:0] in_price, 
    input logic [SIZE_WIDTH-1:0] in_size, 

    input logic pop,  //comes in from arbiter
    
    output logic empty, 
    output logic head_side, 
    output logic [PRICE_WIDTH-1:0] head_price, 
    output logic [SIZE_WIDTH-1:0] head_size,
    output logic overflow_latched

);
    localparam PTR_WIDTH= $clog2(FIFO_DEPTH);
    initial begin
        if(FIFO_DEPTH<2 || ((FIFO_DEPTH & (FIFO_DEPTH-1)) !=0))begin
            //only powers of 2 depth accepted
            $fatal(1,"invalid fifo depth make it pwoer of 2");
        end
    end

    logic [PRICE_WIDTH-1:0] mem_price [FIFO_DEPTH-1:0] ;
    logic  mem_side[FIFO_DEPTH];
    logic [SIZE_WIDTH-1:0] mem_size [FIFO_DEPTH-1:0];

    logic [PTR_WIDTH-1:0] wr_ptr, rd_ptr;
    logic [PTR_WIDTH-1:0] count;

    logic full;
    assign full = (count==$clog2(FIFO_DEPTH)'(FIFO_DEPTH-1));
    assign empty= (count==0);

    logic last_valid, last_side;
    logic [PRICE_WIDTH-1:0] last_price;
    logic [SIZE_WIDTH-1:0] last_size;

    logic is_new= in_fire &&(!last_valid || 
    (in_side != last_side) ||
    (in_price != last_price) ||
    (in_size != last_size));

    logic should_pop, should_push;
    assign should_pop = pop && !empty;
    assign should_push = is_new && (!full || should_pop);

    assign head_side= mem_side[rd_ptr];
    assign head_price= mem_price[rd_ptr];
    assign head_size= mem_size[rd_ptr];

    always_ff @( posedge clk ) begin
        if(!rst_n) begin
            wr_ptr<=0;
            rd_ptr<=0;
            count<=0;
            last_valid<=0;
            last_side<=0;
            last_size<=0;
            overflow_latched<=0;
        end else begin
            // if(!in_fire)
            //     last_valid<=0;
            if (should_push) begin
                mem_price[wr_ptr]<=in_price;
                mem_side[wr_ptr]<=in_side;
                mem_size[wr_ptr]<=in_size;
                wr_ptr<=wr_ptr+1;
                last_valid<=1;
                last_side<=in_side;
                last_price<=in_price;
                last_size<=in_size;
            end else if(is_new && full)begin
                overflow_latched<=1;
            end
            
            if(should_pop)begin
                rd_ptr<=rd_ptr+1;
            end
            
            if(should_push && !should_pop)begin
                count<=count+1;
            end else if(!should_push && should_pop) begin
                count<=count-1;
            end
        end
    end
    
endmodule

module out_arbiter #(
    parameter int NUM_SYMBOLS=4,
    parameter int PRICE_WIDTH=32,
    parameter int SIZE_WIDTH=32,
    parameter int SYMBOL_WIDTH=16, 
    parameter int FIFO_DEPTH=4
) (
    input logic clk, rst_n,
    input logic approved_out [NUM_SYMBOLS],
    input logic approved_side [NUM_SYMBOLS],
    input logic [PRICE_WIDTH-1:0] approved_price [NUM_SYMBOLS],
    input logic [SIZE_WIDTH-1:0] approved_size [NUM_SYMBOLS],

    output logic grant_valid, 
    output logic [SYMBOL_WIDTH-1:0]grant_symbol_id, 
    output logic grant_side,
    output logic [PRICE_WIDTH-1:0] grant_price,
    output logic [SIZE_WIDTH-1:0] grant_size,
    input logic grant_ack, //if serialiser ack the granted order pop it

    output logic overflow_latched[NUM_SYMBOLS]
);

    localparam int SYMBOL_INDX_W = $clog2(NUM_SYMBOLS);
    logic fifo_empty [NUM_SYMBOLS];
    logic head_side [NUM_SYMBOLS];
    logic [PRICE_WIDTH-1:0] head_price [NUM_SYMBOLS];
    logic [SIZE_WIDTH-1:0] head_size [NUM_SYMBOLS];
    logic [NUM_SYMBOLS-1:0] pop_vector;
    
    logic [SYMBOL_INDX_W-1:0] rr_ptr;
    logic [SYMBOL_INDX_W-1:0] winner;
    logic found;

    genvar i;

    generate
        for(i=0;i<NUM_SYMBOLS;i++)begin : genhehehe
            assign pop_vector[i] = grant_ack && found && (winner==i);
            symbol_fifos #(

            ) symbol_fifo_mod(
                .clk(clk),
                .rst_n(rst_n),
                .in_fire(approved_out[i]),
                .in_side(approved_side[i]), 
                .in_price(approved_price[i]),
                .in_size(approved_size[i]),
                .pop(pop_vector[i]),
                .empty(fifo_empty[i]),
                .head_side(head_side[i]), 
                .head_price(head_price[i]),
                .head_size(head_size[i]), 
                .overflow_latched(overflow_latched[i])
            );
        end
    endgenerate

    always_comb begin : combehehehe
        int indx;
        found =0;
        winner = rr_ptr;
        for(int i =0;i<NUM_SYMBOLS;i++)begin
            indx=(int'(rr_ptr) + i)%NUM_SYMBOLS;
            if(!found && !fifo_empty[indx])begin
                winner=indx[SYMBOL_INDX_W-1:0];
                found=1;
            end
        end
    end

    assign grant_valid=found;
    assign grant_symbol_id= SYMBOL_WIDTH'(winner);
    assign grant_side=head_side[winner];
    assign grant_price=head_price[winner];
    assign grant_size=head_size[winner];

    always_ff @(posedge clk)begin
        if(!rst_n) begin
            rr_ptr<=0;
        end else if(grant_ack && found) begin
            rr_ptr<=(winner === ($clog2(NUM_SYMBOLS))'(NUM_SYMBOLS-1))? 0: winner+1;
        end
    end

endmodule


`default_nettype wire