module sincos (
    input clk,
    input rst_n,
    input start,
    input [3:0] n_iter,
    input signed [16:0] angle_in,
    output signed [15:0] cos_out,
    output signed [15:0] sin_out,
    output done
);
    
    wire load;
    wire step;
    wire [3:0] idx;
    wire signed [15:0] step_angle;
    wire sign_sin;
    wire sign_cos;
    wire [16:0] reduced_angle;
    wire signed [15:0] x;
    wire signed [15:0] y;
    
    full_circle fc(
        .angle_in(angle_in),
        .sign_sin(sign_sin),
        .sign_cos(sign_cos),
        .reduced_angle(reduced_angle)
        
    );
    

    cordic ctrl (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .n_iter(n_iter),
        .load(load),
        .step(step),
        .idx(idx),
        .done(done)
    );

    lookup_table rom (
        .idx(idx),
        .step_angle(step_angle)
    );

    datapath dp (
        .clk(clk),
        .rst(rst_n),
        .load(load),
        .step(step),
        .angle_in(reduced_angle),
        .atan(step_angle),
        .idx(idx),
        .x(x),
        .y(y),
        .z()
    );
    
    sign_adjustment sa(
        .x(x),
        .y(y),
        .sign_sin(sign_sin),
        .sign_cos(sign_cos),
        .sin_out(sin_out),
        .cos_out(cos_out)
        
    );

endmodule
