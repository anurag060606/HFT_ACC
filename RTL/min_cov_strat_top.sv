//top module for the pathB module
module min_cov_strat_top #(
    parameter  PERIOD = 100_000, //the strategy runs every PERIOD clock cyles
    parameter FILL_UP=64, //successful samples required before solving 
    parameter BPC=2
) (
    input clk, rst_n, 
    input logic [30:0] capital, //portfolio capital in cents
    input logic [31:0] best_bid[4],
    input logic [31:0] best_ask[4],
    input logic best_ask_valid[4],
    input logic best_bid_valid[4],

    output logic approved_fire[4],
    output logic approved_side[4],
    output logic [31:0] approved_price[4],
    output logic [31:0] approved_size[4],
    output logic cycle_done, solved, 
    output logic [2:0] solver_error
);
    
    typedef enum logic [3:0] {  IDLE, RET, RET_WAIT, COV, COV_WAIT, SOLVE, SOLVE_WAIT, MITI, MITI_WAIT, FINISH } fsm_state;
    fsm_state state;
    logic [31:0] timer, samples;
    logic tick;
    always_ff @( posedge clk ) begin 
        if(!rst_n || tick)
            timer<=0;
        else
            timer<=timer+1; 
    end
    assign tick= (timer==PERIOD-1);

    logic [3:0] bv_packed, av_packed;
    for(genvar i=0;i<4;i++) begin: valid_signal_pack
        assign bv_packed[i]=best_bid_valid[i];
        assign av_packed[i]=best_ask_valid[i];
    end

    logic ret_done, ret_ok, cov_done, sol_done, sol_busy, miti_done;
    logic [3:0][31:0]wstar;
    logic [3:0][32:0]midtimestwo;
    logic [3:0][21:0]ret;
    logic [3:0][3:0][47:0]kmat;
    logic [2:0] err;

    returns #(
        .BPC(BPC)
    )u_returns(
        .clk        (clk),
        .rst_n      (rst_n),
        .start      (state==RET),
        .best_bid   (best_bid),
        .best_ask   (best_ask),
        .bid_valid  (bv_packed),
        .ask_valid  (av_packed),
        .done       (ret_done),
        .ok         (ret_ok),
        .midtimestwo(midtimestwo),
        .ret        (ret)
    );

    covariance  #(
        .LAMBDA(5)
    ) u_covariance
    (
        .clk    (clk),
        .rst_n  (rst_n),
        .start  (state==COV),
        .ret    (ret),
        .done   (cov_done),
        .kmat   (kmat)
    );

    mv_solver #(
        .KWIDTH     (48),
        .FBITS      (28),
        .ITER       (24),
        .MINPIVOT   (14),
        .WOUTFBITS  (16),
        .WOUTBITS   (32),
        .BPC        (BPC)
    ) u_mv_solver (
        .clk    (clk),
        .rst_n  (rst_n),
        .start  (state==SOLVE),
        .k_in   (kmat),
        .busy   (sol_busy),
        .done   (sol_done),
        .error  (err),
        .wstar  (wstar)
    );

    miti_order_gen #(
        .MAX_ORDER  (1024),
        .MIN_ORDER  (10),
        .LOT_LOG    (0),
        .BPC        (BPC)
    ) u_miti_order_gen (
        .clk         (clk),
        .rst_n       (rst_n),
        .capital(capital),
        .start       (state==MITI),
        .w           (wstar),
        .midtimestwo (midtimestwo),
        .curr_bid    (best_bid),
        .curr_ask    (best_ask),
        .bid_valid   (bv_packed),
        .ask_valid   (av_packed),
        .done        (miti_done),
        .fire        (approved_fire),
        .side        (approved_side),
        .price       (approved_price),
        .size        (approved_size)
    );

    always_ff @( posedge clk ) begin
        cycle_done<=0;
        if(!rst_n) begin
            state<=IDLE;
            samples<=0;
            solved<=0;
            solver_error<=0;
        end else begin
            case (state)
                IDLE:begin
                    if(tick) begin
                        solved<=0;
                        solver_error<=0;
                        state<=RET;
                    end
                end
                RET: state<=RET_WAIT;
                RET_WAIT: if(ret_done) 
                            state<=ret_ok?COV:FINISH;
                COV: state<=COV_WAIT;
                COV_WAIT: begin
                    if(cov_done) begin
                        if(samples<FILL_UP)
                            samples<=samples+1;
                        state<=(samples>=FILL_UP-1)? SOLVE:FINISH;
                    end
                end
                SOLVE: state<=SOLVE_WAIT;
                SOLVE_WAIT: if(sol_done) begin
                    solved<=1;
                    solver_error<=err;
                    state<=(err==3'd0)?MITI:FINISH;
                end
                MITI: state<=MITI_WAIT;
                MITI_WAIT: if(miti_done) state<=FINISH;
                FINISH: begin
                    cycle_done<=1;
                    state<=IDLE;
                end
                default: state<=IDLE;
            endcase
        end
    end

endmodule