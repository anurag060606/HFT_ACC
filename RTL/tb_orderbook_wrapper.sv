import itch_package::*;
module tb_orderbook_wrapper (
);
    
    logic clk, rst_n, start;
    itch_msg_t msg_in;
    logic busy,done, best_ask_valid,best_bid_valid;
    logic [31:0] best_bid,best_ask;
    logic [31:0] best_bid_size, best_ask_size;

    orderbook_wrapper dut(
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .busy(busy),
        .done(done),
        .msg_in(msg_in),
        .best_bid(best_bid),
        .best_bid_size(best_bid_size),
        .best_bid_valid(best_bid_valid),
        .best_ask(best_ask),
        .best_ask_size(best_ask_size),
        .best_ask_valid(best_ask_valid)
    );

    initial begin
        clk=0;
        forever begin
            #5 clk=~clk;
        end
    end

    task automatic push_order(
        input logic [1:0] msg_type,
        input logic [63:0] order_id,
        input logic side,
        input logic [31:0] price,
        input logic [31:0] size
    );
        $display(">>>Pushing order: Type: %0d ID: %0d Side: %0d Price: %0d Size: %0d<<<", msg_type, order_id, side, price, size);
        @(posedge clk);
        msg_in.valid=1;
        msg_in.msg_type = msg_type;
        msg_in.order_id=order_id;
        msg_in.symbol_id=16'd0;
        msg_in.side=side;
        msg_in.price=price;
        msg_in.size=size;
        start=1;

        @(posedge clk)
        start=0;
        msg_in.valid=0;

        while(!done)
            @(posedge clk);
        @(posedge clk);
    endtask

    // always @(posedge clk) begin
    // $display(
    //     "t=%0t start=%b busy=%b done=%b valid=%b msg_type=%b bid_valid=%b bid=%0d bid_size=%0d",
    //     $time,
    //     start,
    //     busy,
    //     done,
    //     msg_in.valid,
    //     msg_in.msg_type,
    //     best_bid_valid,
    //     best_bid,
    //     best_bid_size
    // );
    // end

    

    localparam logic [1:0] ADD = 2'b00, CANCEL = 2'b01, EXECUTE = 2'b10, DELETE = 2'b11;
    localparam logic BUY = 1'b0, SELL = 1'b1;

    initial begin
        $display("Starting testbench");
        rst_n=0;
        repeat(5) @(posedge clk);
        rst_n=1;
        //bid side highest is best
        push_order(ADD, 64'd1, BUY, 32'd9500, 32'd100);
        repeat(30) @(posedge clk);
        push_order(ADD, 64'd2, BUY, 32'd9700, 32'd400);
        repeat(30) @(posedge clk);
        push_order(ADD, 64'd3, BUY, 32'd9400, 32'd60);
        repeat(30) @(posedge clk);
        push_order(ADD, 64'd4, BUY, 32'd9900, 32'd300);

        //ask side lowest is best
        repeat(30) @(posedge clk);
        push_order(ADD, 64'd5, SELL, 32'd9100, 32'd1000);
        repeat(30) @(posedge clk);
        push_order(ADD, 64'd6, SELL, 32'd9200, 32'd600);
        repeat(30) @(posedge clk);
        push_order(ADD, 64'd7, SELL, 32'd8900, 32'd40);

        //cancel order
        //cancel best avalailabke bid
        repeat(30) @(posedge clk);
        push_order(CANCEL, 64'd4, BUY, 32'hFFFF, 32'hFFFF);
        //cancel best available ask
        repeat(30) @(posedge clk);
        push_order(CANCEL, 64'd7, SELL, 32'hFFFF, 32'hFFFF);

        //delete best available bid
        repeat(30) @(posedge clk);
        push_order(DELETE, 64'd2, BUY, 32'hFFFF, 32'hFFFF);
         
        //delete best available ask
        repeat(30) @(posedge clk);
        push_order(DELETE, 64'd5, SELL, 32'hFFFF, 32'hFFFF);


        //execute current best available bid
        repeat(30) @(posedge clk);
        push_order(EXECUTE, 64'd1, BUY, 32'hFFFF, 32'd50);

        //execute current best available ask
        repeat(30) @(posedge clk);
        push_order(EXECUTE, 64'd6, SELL, 32'hFFFF, 32'd500);

    end

    initial
    begin
        #5000
        $finish;
    end

    initial begin
        $dumpfile("tb_orderbook_wrapper.vcd");
        $dumpvars(0, tb_orderbook_wrapper);
    end

endmodule

