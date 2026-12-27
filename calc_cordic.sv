module calc_cordic 
#(
    parameter ITER =24,
    parameter WIDTH=34
)
(
    input logic clk, 
    input logic rst_n, 
    input logic start, 
    input logic [1:0] column_no, 
    input logic [4:0][WIDTH-1:0] inp1,
    input logic [4:0][WIDTH-1:0] inp2,

    output logic [4:0][WIDTH-1:0] out1,
    output logic [4:0][WIDTH-1:0] out2,
    output logic done
);
    logic busy;
    logic [$clog2(ITER)-1:0] n;
    logic up; //to decide diretion of current cordic iteration
    logic flip; //to decide if rows should be negated initially
    //flip is important flag 
    //the current implementation checks y's sign for cordic rotation, if its positive, we decrease it, if its negative we increase it to reach 0
    //if the pivot point is positive, up flag alone can make sure that the increase and decrease happen so that y becomes 0 
    //but if the pivot point is negative, up alone isnt enough because its checking the sign of y only
    //if the pivot element x is negative, the cordic logic implemented in the module actually takes the element y further away from 0
    //so its imperative that the starting pivot element x be non negative and that's what is done using flip as a flag
    //if starting pivot element x is negative, we negate both x and y (by negating the entire rows) so pivot becomes positive and now the algo increases or decreases y to 0 correctly 

    //up on the otherhand decides the direction for the cordic iteration (di as in the documentation) 
    //if the second number (y in the [x, y]^T example) is positive, we wanna decrease it to 0 so up =0 
    //if its negative we wanna increase it to 0, so up=1

    assign up = out2[{1'b0, column_no}][WIDTH-1];
    assign flip = inp1[{1'b0, column_no}][WIDTH-1];

    always_ff @(posedge clk) begin
        done<=0;
        if(!rst_n) begin
            busy<=0;
        end else  if (start && !busy)begin
            busy<=1;
            n<=0;
            for(int i=0;i<5;i++)begin
                out1[i] <= flip? -inp1[i]:inp1[i];
                out2[i] <= flip? -inp2[i]:inp2[i];
            end
        end else if(busy) begin
            for(int i= 0; i<5; i++)begin
                if(up) begin
                    out1[i]<=out1[i]-WIDTH'($signed(out2[i])>>>n);
                    out2[i]<=out2[i]+WIDTH'($signed(out1[i])>>>n);
                end else begin
                    out1[i]<=out1[i]+WIDTH'($signed(out2[i])>>>n);
                    out2[i]<=out2[i]-WIDTH'($signed(out1[i])>>>n);
                end
            end
            n <=n+1;
            if(32'(n)==ITER-1)begin
                busy<=0;
                done<=1;
            end
        end
    end
endmodule

//final thoughts- so there's spatial parallelism of 5 cordic operations at the same time
//there are 24 cordic iterations + 1 initial load = 25 cycles for each rotation
//for 4x4 matrix we need 6 rotation meaning 25*6 =150 cycles from this module 