module restoring_divider #(
    parameter NWIDTH=86,
    parameter DWIDTH=48,
    parameter QWIDTH=46,
    parameter BPC=2
) (
    input logic clk, 
    input logic rst_n, 
    input logic start, 
    input logic [6:0] qBitsReq,
    input logic signed [NWIDTH-1:0] num,
    input logic signed [DWIDTH-1:0] den, 
    output logic done, of, 
    output logic signed [QWIDTH-1:0] quo
);
    logic busy;
    logic neg;
    logic [6:0] left, width; //left to check number of quotiet bits not generated yet
    ///width stores oriignally requested quotient width
    logic [NWIDTH-1:0] num_mag, high;
    //nu_mag for storing absolute value of numerator
    //high is the upper portion of numerator after right shift of qBitsReq
    logic [DWIDTH-1:0] den_mag, d;
    //den_mag for absolute value of denominator 
    //d is divisor, keeping a copy of divisor 
    logic [DWIDTH-1:0] rem;
    //partial remainder register
    logic [QWIDTH-1:0] low, q;
    //low for storing remaining num bits that are not processed yet; it is shifted left on every iteration like in the algo
    //q stores the quotient as the algo processes
    logic [DWIDTH-1:0] rem_n;
    logic [QWIDTH-1:0] low_n, q_n;
    //next state reg
    logic [QWIDTH-1:0] limit;
    //to store absolute value of most negative number possible for the given width used to check for overflow

    assign num_mag=num[NWIDTH-1]? NWIDTH'(-num):NWIDTH'(num);
    assign den_mag=den[DWIDTH-1]? DWIDTH'(-den):DWIDTH'(den);


    assign high = num_mag>>qBitsReq;
    //since the divider is only gonna generate qBitsReq quotient bits, the upper bits are extracted and handled through the initial remainder and overflow check

    always_comb begin :
        logic [DWIDTH:0] trial;
        rem_n=rem;
        low_n=low;
        q_n=q;
        for(int b=0;b<BPC;b++)begin
            trial={rem_n, low_n[QWIDTH-1]};
            if(trial>={1'b0, d}) begin
                rem_n=DWIDTH'(trial-{1'b0, d});
                q_n={q_n[QWIDTH-2:0], 1'b1};
            end else begin
                rem_n=DWIDTH'(trial);
                q_n={q_n[QWIDTH-2:0], 1'b0};
            end
            low_n=low_n<<1;
        end
    end

    assign limit= QWIDTH'(1)<<(width-1);

    always_ff @( posedge clk ) begin :

        done<=0;
        if(!rst_n) begin
            busy<=1'b0;
        end else if (start && !busy) begin
            if(high>=NWIDTH'(den_mag))begin
                done<=1;
                of<=1;
            end else begin
                busy<=1;
                neg<=num[NWIDTH-1]^den[DWIDTH-1];
                d<=den_mag;
                rem<=DWIDTH'(high);
                low<=QWIDTH'(num_mag) << (QWIDTH - 32'(qBitsReq));
                q<=0;
                left<=qBitsReq;
                width<=qBitsReq;
            end
        end else if (busy) begin
            if(left!=0) begin
                rem<=rem_n;
                q<=q_n;
                low<=low_n;
                left<=left-BPC;
            end else begin
                busy<=0;
                done<=1;
                of<=neg? (q>limit) : (q>=limit);
                quo<=neg? -$signed(q): $signed(q);
            end
        end
    end
endmodule