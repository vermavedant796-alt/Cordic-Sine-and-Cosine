module sincos (
    input clk,
    input rst_n,
    input start,
    input [3:0] n_iter,
    input signed [15:0] angle_in,
    output signed [15:0] cos_out,
    output signed [15:0] sin_out,
    output done
);

    wire load;
    wire step;
    wire [3:0] idx;
    wire signed [15:0] step_angle;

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
        .angle_in(angle_in),
        .atan(step_angle),
        .idx(idx),
        .x(cos_out),
        .y(sin_out),
        .z()
    );

endmodule
