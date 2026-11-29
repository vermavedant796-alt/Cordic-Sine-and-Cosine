module sign_adjustment(
    input signed [15:0] x,
    input signed [15:0] y,
    input sign_sin,
    input sign_cos,
    output reg signed [15:0] sin_out,
    output reg signed [15:0] cos_out
    
);
always @(*) begin
    sin_out=0;
    cos_out=0;
    if(sign_sin) begin //sine is negative
        sin_out=-y;
        end
    else
        sin_out=y; //sine is poitive
    if(sign_cos) begin
        cos_out=-x; //cosine is negative
        end
    else
        cos_out=x; //cosine is positive
    end
    
endmodule
