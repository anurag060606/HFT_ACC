//big dawg
//im thinking of making this module for the entire linear equation solving pipeline
//refer to presentation1.pdf to know the context
//so we start with QRy=1 get Ry=Q^T1 solve this linear equation system with backsubstitution to get y1 y2 y3 y4 
//normalise the matrix y which is ultimately the wieght matrix 
//so we'll have a qr decomposer, cordic rotators and then hardware for backsubstitution 
//for divisiosn we will be using the restoring division module used earlier


//important : datapath widths for this solver
//there's multiple datapaths
//the input covariance matrix elements come in width of 48 by default
//the qr datapath width is 34 by default (used for augmented matrix)
//for storing y1 y2 y3 y4 we have registers of 46 bits this is to make sure that division by a very small pivot doesnt result in overflow
//to solve the problem of extremely small pivot we restrict pivot element to be at least 2^-14 using parameter MINPIVOT rejecting pivot smaller than 2^(FBITS-MINPIVOT) in fixed point precision
//the accumulator is 80 bits Back-substitution accumulator width.
// A W-bit value multiplied by a YW-bit value can produce
// W+YW bits. Two additional guard bits accommodate the
// accumulation of multiple productss 


module mv_solver #(
    parameter KWIDTH=48,
    parameter FBITS=28,
    parameter ITER=24,
    parameter MINPIVOT=14,
    parameter WOUTFBITS=16,
    parameter WOUTBITS=32,
    parameter BPC=2 
) ( 
    input logic clk, rst_n, start, 
    input logic [3:0][3:0][KWIDTH-1:0] k_in, //hardcoded for 4x4 covariance matrix; this is why we cant extend my implementation for a system maintaining more or less than 4 stocks

    output logic busy, done,
    output logic [2:0] error, //for debugging purpose
    //erorr code  : diagnosis
    // 000 alright normal function
    // 001 non posiitive diagonal variance
    // 010 pivot too small
    // 011 oveflow during solution calculation
    // 100 negative sum of solution elements
    // 101 overflow in weight calculation
    //110
    //111

    //we'll pass the calculated wstar matrix only if error code is 000; in case of error we wont pass the new weight distribution and wstar would still show the old distribution
    output logic [3:0][WOUTBITS-1:0] wstar
);

    localparam W = FBITS+6; //default 6+28=34 QR datapath width 
    localparam YW = FBITS+ MINPIVOT + 4; //solution width
    localparam SW=YW+2;
    localparam AW=W+YW+2;

    typedef enum logic [3:0] {IDLE, SCALE, ROTATION, ROTATION_LAG, ROW, MAC, YDIV, Y_LAG, SUM , WDIV, W_LAG, FINISH} fsm_state;

    fsm_state state;
    //the fsm sequence or the solver sequence would be wait for start -> scale and prepare augmented matrix -> perform cordic rotations -> prepare for backsubstituion -> divide to get solution elements -> add the 4 solution elements -> normalise the weights -> finish
    //rotation, rotation_lag for the cordic
    //row, mac for backsubstitution prep
    //YDIV and Y_LAG for dividing to get each solution element
    //WDIV and W_LAG for normalisaiton 

    logic [3:0][3:0][KWIDTH-1:0] kmat; //for capturing the k matrix 
    logic [3:0][4:0][W-1:0] augmat; //augmented matrix
    logic [3:0][YW-1:0] ymat;//for intermediate solution val
    logic [3:0][WOUTBITS-1:0] wt;
    logic signed [AW-1:0] acc; //accumulator for back substitution
    logic signed [SW-1:0] total; //to sum the four solution values
    logic [2:0] rot, j; //current rotation step and the column being processed atm
    logic [1:0] i;//current row being processed

    //i was reading reports from different implementations of dsp modules and found out that conditioning matrix is a important step before sending them to sovlers because improper input matrix can overflow during operations by subsequent blocks

    logic bad_variance;
    logic [KWIDTH-1:0] diagonal_or;
    int len;
    logic [3:0][3:0][W-1:0] scaled;

    localparam signed [KWIDTH+FBITS-1:0]FIXEDPOINTONE=(KWIDTH+FBITS)'(1)<<FBITS;

    always_comb begin
        bad_variance=0;
        diagonal_or=0;
        for(int r=0;r<4;r++)begin
            if($signed(kmat[r][r])<=0)
                bad_variance=1;
            diagonal_or |=kmat[r][r];//estimating the bit length of largetst diagnoal entry without comparator trees 
        end
        len=0;
        for(int i=0;i<KWIDTH;i++)
            if(diagonal_or[i])
                len=i+1;//estimating the leftmost set bit for scaling

        for(int r=0;r<4;r++)begin
            for(int c=0;c<4;c++)begin
                logic signed [KWIDTH+FBITS-1:0] v;
                v=(KWIDTH+FBITS)'($signed(kmat[r][c]));//wider temporary array btw
                v=(FBITS>=len)?(v<<<(FBITS-len)):(v>>>(len-FBITS));//this is to bring the max diagnonal element to 1 in fixed point representation 
                //clamping between -1 and 1
                if(v>FIXEDPOINTONE) v=FIXEDPOINTONE;
                if(v< -FIXEDPOINTONE) v =-FIXEDPOINTONE;
                scaled[r][c]=W'(v);
                //after all these operations we can be assured that the max number from the diagonal is one in the fixed point representation 
                //like for example if the largest number in the diagonal is 2^11 we make it 2^11 << (28-11) = 2^28 which is 1 in fixed point representation
                //and if the largest number is 2^46 we make it 2^46 >> (46-28) = 2^28 again making it 1 in fixed point representation 
            end
        end    
    end

    //after conditioning we can rotate the covariance matrix k to get R using cordic
    logic [1:0] ap, at, ac, bp, bt, bc;//cordic control signals p and t signify rows c signifies column; and since we have two cordic cells we have a and b and 3 signals each for both a and b
    logic two;//enabling 2nd cordic
    logic ca_done, cb_done;
    logic [4:0][W-1:0] ca_p, ca_t, cb_p, cb_t; //outputs of cordic

    //the rotation happens in 4 steps in the two cordic cells
    // step 1-(0,1) and (2,3) clear column 0
    // step 2-(0,,2) clears column 0 while (1,3) clears column 1
    // step 3-(1.2) clears column 1,
    // step 4-(2.,3) clears column 2
    always_comb begin
        two =0;
        bp=2;
        bt=3;
        bc=0;
        case (rot)
            3'd0: begin
                //step1
                ap=2'd0;
                at=2'd1;
                ac=2'd0;
                //cordic a eliminating a10
                two=1; //eliminates default a30
            end
            3'd1: begin
                ap=2'd0;
                at=2'd2;
                ac=2'd0;
                //cordic a eliminating a20
                two=1'b1;
                bp=2'd1;
                bt=2'd3;
                bc=2'd1;
                //cordic b eliminating a31
            end
            3'd2:begin
                ap=2'd1;
                at=2'd2;
                ac=2'd1;
                //cordic a eliminates a21
                //cordic b disabled 
            end 
            default: begin
                ap=2'd2;
                at=2'd3;
                ac=2'd2;
                //cordic a eliminates a32
                //cordic b disabled 
            end
            //6 rotations in four steps complete 6 eliminations giving the upper triangular matrix R
        endcase
    end 
    calc_cordic #(
        .ITER(ITER),
        .WIDTH(W)
    ) cordic_a (
        .clk(clk),
        .rst_n(rst_n), 
        .start(state==ROTATION), 
        .column_no(ac),
        .inp1(augmat[ap]),
        .inp2(augmat[at]), 

        .out1(ca_p), 
        .out2(ca_t), 
        .done(ca_done)
    );
    calc_cordic #(
        .ITER(ITER),
        .WIDTH(W)
    ) cordic_b (
        .clk(clk),
        .rst_n(rst_n), 
        .start(state==ROTATION && two), 
        .column_no(bc),
        .inp1(augmat[bp]),
        .inp2(augmat[bt]), 

        .out1(cb_p), 
        .out2(cb_t), 
        .done(cb_done)
    );

    //this leaves us with Ry=b'
    //now we'll have to backsubstitute to get y1 y2 y3 y4 
    //after which we normalise to get wstar

    logic signed [W-1:0] pivot;
    logic [W-1:0] pivot_abs;
    logic y_start; //flag for backsubstitution division starting

    logic w_start;//flag for weight normalisation
    logic  [3:0]d_done;
    logic  [3:0]d_ovf;
    logic [3:0][YW-1:0] d_quotient;
    logic signed [W+YW-1:0] product;

    assign pivot=$signed(augmat[i][{1'b0,i}]);
    //for i=3 pviot is r33 i=2 r22 i=1 r11 i=0 r00 
    assign pivot_abs=pivot[W-1]?W'(-pivot):W'(pivot);
    assign product=$signed(augmat[i][j])*$signed(y[j[1:0]]);
    assign y_start= (state==YDIV) && (pivot_abs >= W'(1<<(FBITS-MINPIVOT))); //important: we are checking if the pivot is big enough because if it's not big enough, it can cause numerical instability or overflow producing incorrect result; we have a parameter in this module MINP which decided the minimum magnitude of the pivot element the threshold is 2^(FBITS-MINP) default =2^28-14=2^14

    assign w_start=state==WDIV && total>0;


    for (genvar g = 0; g < 4; g++) begin :divisors
        logic str;//start signall
        logic signed [AW-1:0] num;//numeratior
        logic signed [SW-1:0] den;//denominator
        logic [6:0] bits; //requested quotient width 
        logic is_y;//tells if the divider is doing back substitution or not
        assign is_y= (g==0) && (state==YDIV); //arbitrarily chosen only divider 0 for backsubstitution
        assign str   = w_start || ((g == 0) && y_start);
        //all dividers do normalisation but only one divider does backsubstitutio
        //because during backsubstitution only one equation can be solved so we cant have spatial parallelism there
        assign num=is_y? acc: AW'($signed(ymat[g]))  <<<WOUTFBITS;//depending on if the divisor is doing backsubstitution or normalisation the numerator is chosen
        assign den=is_y? SW'(pivot):total; //for back substitution divide by pivot and for normalisation divide by total (y1+y2+y3+y4)
        assign bits= is_y? 7'(YW):7'(WOUTBITS); //tells the divider how many quotient bits are requested back substitution uses YW weight calculation uses WW

        restoring_divider #(
            .NWIDTH(AW),
            .DWIDTH(SW),
            .QWIDTH(YW), 
            .BPC(BPC)
        )u_res_div(
            .clk(clk),
            .rst_n(rst_n),
            .start(str),
            .qBitsReq(bits),
            .num(num),
            .den(den),
            .done(d_done[g]),
            .of(d_ovf[g]),
            .quo(d_quotient[g])
        );

    end

    logic [3:0] got, bad;
    //got tracks which dividers have completed
    //bad tracks which dividers reported overflow
    assign busy = (state != IDLE);

    always_ff @( posedge clk ) begin
        done<=0;
        if(!rst_n) begin
            state<=IDLE;
            error <=0;
            wstar<=0;
        end else begin
            case (state)
                IDLE: if (start) begin
                    kmat<=k_in;
                    error<=0;
                    state<=SCALE;
                end
                SCALE:begin
                    for(int r=0;r<4;r++)begin
                        for(int c=0;c<4;c++)begin
                            augmat[r][c]<=scaled[r][c];//copy scaled values into augmat
                        end
                        augmat[r][4]<=W'(1<<(FBITS-2));//fifth column of augmented matrix; should be 1 (or 2^28 in fixed point representation) but ive arbitrarily set it to 0.25 this is because it helps keep the matrix elements low reducing chances of overflow it couldve been 1/2 or 1/8 even there's no right answer
                    end
                    rot<=0;
                    if(bad_variance) begin
                        error<=3'd1;
                        state<=FINISH;
                    end else 
                        state<=ROTATION;
                end
                ROTATION: begin
                    state<=ROTATION_LAG;
                end
                ROTATION_LAG: begin
                    if(ca_done) begin
                        augmat[ap] <=ca_p;
                        augmat[at]<=ca_t;
                        augmat[at][{1'b0,ac}]<=0;
                        if(two) begin
                            augmat[bp]<=cb_p;
                            augmat[bt]<=cb_t;
                            augmat[bt][{1'b0,bc}]<=0;
                        end
                        rot<=rot+3'd1; //combinational logic sleects the next pair of row and column for elimination
                        i<=2'd3;//for back substitution solving
                        state<= (rot==3'd3)? ROW:ROTATION;
                    end
                end
                ROW: begin
                    //backsubstitution begins here
                    acc<=AW'($signed(augmat[i][4]))<<<FBITS; 
                    //augmat[i][4]: gets the RHS value from column 4 of row i i.e the RHS of the equation or bi 
                    //shifts it left by F bits to maintain the required fixed point precision
                    j<={1'b0, i} + 3'd1; //for solving upper traingular systen 
                    //xi= (bi - sigma from (j=i+1) to (3) [Rijxj])/ Rii
                    state<=MAC;
                end
                MAC: if(j<3'd4) begin
                    //We already initialised acc with bi Now we subtract each Rij*xj
                    acc<=acc - AW'(product);
                    j<=j+3'd1;
                end else state<=YDIV;
                YDIV: begin
                    //this state initiates the division required to calculate the current solution element
                    if(y_start) state<=Y_LAG;
                    else begin
                        error<=3'd2;
                        state<=FINISH;
                    end
                end
                Y_LAG: begin
                    //only using divider 0 for backsubstitution thats why only that is used in this case block 
                    if(d_done[0]) begin
                        y[i]<=d_quotient[0]; //store the quotient returned by the divider in the current solution position
                        if(d_ovf[0]) begin
                            error<=3'd3;
                            state<=FINISH;
                        end else if (i==2'd0)
                        //Remember, back-substitution works backwards: y3->y2->y1->y0 if i == 0 we've calculated all four solution elements
                            state<=SUM;
                        else begin
                            i<=i-2'd1;
                            state<=ROW;
                        end
                    end
                end
                SUM: begin
                    total <= SW'($signed(y[0])) + SW'($signed(y[1]))
                        + SW'($signed(y[2])) + SW'($signed(y[3]));
                    state <= WDIV;
                end
                WDIV: 
                    if (total <= 0) begin
                        error <= 3'd4;
                        state <= FINISH;
                    end
                    else begin
                        got <= '0;
                        bad <= '0;
                        state <= W_LAG;
                    end
                W_LAG: begin
                    for (int g = 0; g < 4; g++)
                        if (d_done[g]) begin
                            got[g] <= 1'b1;
                            bad[g] <= d_ovf[g];
                            wt[g]  <= WOUTBITS'(d_quotient[g]);
                        end
                    if (&got) begin
                        if (|bad) error <= 3'd5;
                        state <= FINISH;
                    end
                end
                FINISH: begin
                    if (error == 3'd0) wstar <= wt;
                    done  <= 1'b1;
                    state <= IDLE;
                end
                default: state<=IDLE;
            endcase
        end
    end    
endmodule