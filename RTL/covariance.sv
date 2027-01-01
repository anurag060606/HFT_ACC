//so we need to build the covariance matrix only after that can we power the entire pipeline
//alright so as mentioned in presentation1.pdf we've got to implement EWMA 
//important assumption is that the mean of all the stocks' return is 0 

module covariance #(
    parameter LAMBDA = 5
) (
    input logic clk,rst_n, start, 
    input logic [3:0][21:0] return,
    output logic done, 
    output logic [3:0][3:0][47:0] kmat
);

    logic [3:0][3:0][47:0] nextmat;
    for (genvar r =0; r<4;r++) begin :rows
        for(genvar c=0;c<r;c++) begin : duplicates
            assign nextmat[r][c]='0;
        end
        for (genvar c =r;c<4;c++) begin
            logic signed [43:0] product;
            logic signed [42:0] delta;
            assign product= $signed (return[r])*$signed(return[c]);
            assign delta=49'(product) - 49'($signed(kmat[r][c]));
            assign nextmat[r][c]=$signed(kmat[r][c]) + 48'(delta >>>LAMBDA);
        end
    end

    always_ff @( posedge clk ) begin :

        done<=0;
        if(!rst_n) kmat<=0;
        else if(start) begin
            for(int r=0;r<4;r++) begin
                for(int c=0;c<4;c++) begin
                    kmat[r][c]<= (c>=r)?nextmat[r][c]:nextmat[c][r];
                end
                done<=1;
            end
        end
    end
endmodule
