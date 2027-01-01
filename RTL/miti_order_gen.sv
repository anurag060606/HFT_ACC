//the point of mitigation order generation module is that when you have a target portfolio calculated from all the maths that we did, we wanna have a way to reach taht target portfolio from the current portfolio which we have right now
//and to do this we're gonna receive the target weights, compare them with our current weights
//determine whether to buy or sell stocks
//get number of stocks to buy or sell subject to order size restrictions
//check whether a valid market quote exists
//generate orders for all four stocks simultaneously 
//update internal position estimates

//The position is updated when an order is sent, not when it is filled.
//That means this RTL does not wait for exchange execution reports. It assumes that sending an order is enough to update its internal position estimate.

module miti_order_gen #(
    parameter MAX_ORDER=1024,
    parameter MIN_ORDER = 10,
    parameter LOT_LOG=0,
    parameter BPC= 2

) (
    input logic clk, rst_n, start, 
    input logic [30:0] capital,
    input logic [3:0][31:0] w,
    input logic [3:0][32:0] midtimestwo, 
    input logic [31:0] curr_bid[4],
    input logic [31:0] curr_ask[4],
    input logic [3:0] bid_valid, ask_valid,
    
    output logic done, 
    output logic fire[4], side[4],
    output logic [31:0] price[4],
    output logic [31:0] size[4]
);

    localparam signed [31:0] WMAX = 32'sd2<<<16;
    typedef enum logic [1:0] { IDLE, DIV, WAIT, SEND } fsm_state;
    fsm_state state;

    logic [3:0] d_done, got, sell, want;
    //sell tells us if the stock has to be bought or sold;
    //if sell=0 -> buy else sold
    //want determines if an actuak order should be sent (meaning if the number of stocks required to sell or buy is lesser than minimum qty, this signal is 0 else 1)

    logic [3:0][31:0] qty;
    logic signed [3:0][31:0]  pos;
    logic [30:0] capital_reg;
    //qty to store the final order quantity 
    // pos:    Current believed position in each stock (in shares).
    //         Signed because positions can be positive or negative:
    //           Positive = LONG position (shares owned).
    //           Negative = SHORT position (shares borrowed and sold).
    //           Zero     = No position.

    for (genvar i=0;i<4;i++) begin: lane
        logic signed [31:0] wc, target; //wc is clamped weight, target is desired number of shares
        logic signed[63:0] value;// money allocated for the stock
        logic d_overflow, overflow_reg;
        logic signed [32:0] delta;
        logic [32:0] mag;
        //first thigns first we should clamp portfolio weight
        assign wc=($signed(w[i])>WMAX)? WMAX : ($signed(w[i])<-WMAX) ? -WMAX: $signed (w[i]) ;
        assign value = (64'(wc)*64'(capital_reg))>>>16;

        restoring_divider #(
            .NWIDTH(64),
            .DWIDTH(34),
            .QWIDTH(32), 
            .BPC(BPC)
        )u_div(
            .clk(clk),
            .rst_n(rst_n),
            .start(state==DIV),
            .qBitsReq(7'd32),
            .num(value),
            .den($signed({2'b0, midtimestwo[i][32:1]})),
            .done(d_done[i]),
            .of(d_overflow),
            .quo(target)
        );

        always_ff @(posedge clk)begin
            if(d_done[i])
                overflow_reg<=d_overflow;
        end 

        assign delta = 33'(target)-33'($signed(pos[i]));
        assign sell[i] = delta[32];
        assign mag = sell[i]? 33'(-delta):33'(delta); 
        assign qty[i]=((mag>33'(MAX_ORDER))?32'(MAX_ORDER):mag[31:0])>> LOT_LOG << LOT_LOG;
        assign want[i]=!overflow_reg && qty[i]>=32'(MIN_ORDER) && (sell[i]?bid_valid[i]:ask_valid[i]);
    end     

    always_ff @( posedge clk ) begin
        done<=0;
        for(int i=0;i<4;i++)begin
            fire[i]<=0;
        end
        if(!rst_n)begin
            state<=IDLE;
            pos<=0;
        end else begin
            case (state)
                IDLE: begin
                    if(start) begin
                        capital_reg<=capital;
                        state<=DIV;
                    end                 
                end
                DIV: begin
                    got<=0;
                    state<=WAIT;
                end
                WAIT: begin
                    got<=got | d_done;
                    if(&got)
                        state<=SEND;
                end
                SEND: begin
                    for(int k=0;k<4;k++)begin
                        if(want[k]) begin
                            fire[k]<=1;
                            side[k]<=sell[k];
                            price[k]<=sell[k]?curr_bid[k]:curr_ask[k];
                            size[k]<= qty[k];
                            pos[k]<=sell[k]? pos[k] - $signed(qty[k]) : pos[k] + $signed(qty[k]);
                        end
                    end
                    done<=1;
                    state<=IDLE;
                end
                default: state<=IDLE;
            endcase
        end
    end
endmodule