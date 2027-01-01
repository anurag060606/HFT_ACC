//this module will calculate the return matrix for the four stocsk which then goes to the covariance module which forms the covairance matrix usning these returns and feeds the pipeleing foward
//return = (current price - previous price)/previous price
//this is simple when you have a single price 
//but in case of stock trade there are two - best ask (lowest price a seller is asking for to sell their stocks) and best bid (the highest someone is willing to pay to buy a stock)
//now for calculating result we must use a combination of both the metrics because leaving one out would be an incorrect assesment of stock demand
// so we use midpoint of the best ask and best buy and use the mid point to calculate the returns
//you can lose even if mid point is increasing lol

module returns #(
    parameter BPC=2
) (
    input logic clk, rst_n, start, 
    input logic [31:0] best_bid[4],
    input logic [31:0] best_ask[4],
    input logic [3:0] bid_valid, ask_valid,
    output logic done, 
    output logic ok, 
    output logic [3:0][32:0] midtimestwo, 
    output logic [3:0][21:0] ret
);

    localparam signed [31:0] RMAX= 32'sd1 <<< 20;
    //a failsafe to catch extreme values arising from invalid quote entering pipeline or abnormal price jumps or data corruption producing extreme return
    //max return restrited to 2^20 in fixed point arithmetic and for 24 fraction bits that's 2^-4 in real numbers =0.0625 -> 6.25%
     
    
    typedef enum logic [2:0] {IDLE, CHECK, DIV, WAIT, FINISH} fsm_state;
    fsm_state state;

    logic [3:0][32:0] prev;
    logic [3:0][31:0] bidreg, askreg;
    logic have_prev, good;
    //have_prev flag for indicating if previous valid price exists
    //good flag for indicating if all four sumbols have valid bids and asks

    always_comb begin
        good = &bid_valid & &ask_valid;
    end
    logic  [3:0] d_done, d_overflow, got;
    //d_done and d_overflow for divisors to indicate if htey are done and if there was any overflow
    //got tracks which divider results have been received by fsm
    logic [3:0][21:0] ret_ans;
    //stores the calculated returns

    for(genvar g=0;g<4;g++) begin
        logic signed [33:0] diff;
        logic signed [31:0] quotient;

        assign diff=$signed({1'b0, midtimestwo[g]}) - $signed({1'b0, prev[g]});

        restoring_divider #(
            .NWIDTH(64),
            .DWIDTH(34),
            .QWIDTH(32), 
            .BPC(BPC)
        )u_res_div(
            .clk(clk),
            .rst_n(rst_n),
            .start(state==DIV),
            .qBitsReq(7'd32),
            .num(64'(diff)<<<24),
            .den($signed({1'b0, prev[g]})),
            .done(d_done[g]),
            .of(d_overflow[g]),
            .quo(quotient)
        );
        assign ret_ans[g]=d_overflow[g] ? 22'(diff<0? -RMAX: RMAX): (quotient>RMAX)?22'(RMAX): (quotient<-RMAX)?22'(-RMAX):22'(quotient);
    end

    logic crossed;
    //an order book is said to be crossed if the bid>ask for that book; this is undesirable for the pipeline because calculating the midpoint for a crossed book might not represent a reliable market price as it might be a result of stale incosistent or incorrectly updated orderbook 
    //in a properly synchronized market someone offering to sell at 101 should be matched against someone willing to buy at 102 the apparent opportunity should disappear through execution if your feed still shows both quotes simultaneously it's probably because of stale data, out of order updates, or feed inconsitency
    assign crossed = (bidreg[0]>askreg[0])||(bidreg[1]>askreg[1])||(bidreg[2] > askreg[2])||(bidreg[3]>askreg[3]);
    logic quoted; //flag to check that all four orderbooks have both sides

    always_ff @( posedge clk ) begin
        done<=0;
        if(!rst_n)begin
            state<=IDLE;
            have_prev<=0;
        end else begin
            case (state)
                IDLE: begin
                    if(start) begin
                        for(int i =0;i<4;i++) begin
                            bidreg[i]<=best_bid[i];
                            askreg[i]<=best_ask[i];
                            midtimestwo[i]<= 33'(best_bid[i]) + 33'(best_ask[i]);
                        end
                        quoted<=good;//saves whether all four books have valid bid and ask quotes; good is combinational assigned earlier look up
                        ok<=0; //ok is cleared because the new transaction hasnt produced a valid return yet
                        state<=CHECK;
                    end
                end
                CHECK: begin
                    if(!quoted || crossed )
                    //if any one of the bid or ask is invalid OR any one order book is crossed finish and dont calculate anything
                        state<=FINISH;
                    else if(!have_prev) begin
                        //in case this is the first valid snapshot store it into prev without calculating results
                        prev<=midtimestwo;
                        have_prev<=1;
                        state<=FINISH;
                    end else if (midtimestwo==prev)
                        state<=FINISH;
                    else 
                        state<=DIV;
                end
                DIV: begin
                    got<=0;//clear all four diviison completion flags.
                    state<=WAIT;
                end
                WAIT: begin
                    for(int g=0;g<4;g++) begin
                        if(d_done[g]) begin
                            ret[g]<=ret_ans[g];
                            got[g]<=1;
                        end
                    end
                    if(&got) begin
                        prev<=midtimestwo;
                        ok<=1;
                        state<=FINISH;
                    end
                end
                FINISH: begin   
                    done<=1;
                    state<=IDLE;
                end
                default: state<=IDLE;
            endcase
        end 
    end
endmodule