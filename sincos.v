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
    wire signed [16:0] step_angle;
    wire sign_sin;
    wire sign_cos;
    wire signed [16:0] reduced_angle;
    wire signed [15:0] x;
    wire signed [15:0] y;

    // clamp n_iter to the 12 entries the lookup_table actually has
    wire [3:0] n_iter_c = (n_iter > 4'd12) ? 4'd12 : n_iter;
    
    full_circle fc(
        .angle_in(angle_in),
        .sign_sin(sign_sin),
        .sign_cos(sign_cos),
        .reduced_angle(reduced_angle)
        
    );

     // latch the quadrant signs when the computation starts
    reg sign_sin_q, sign_cos_q;
    always @(posedge clk) begin
        if (!rst_n) begin
            sign_sin_q <= 1'b0;
            sign_cos_q <= 1'b0;
        end
        else if (load) begin
            sign_sin_q <= sign_sin;
            sign_cos_q <= sign_cos;
        end
    end

    //control FSM
    controlpath ctrl (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .n_iter(n_iter_c),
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
        .sign_sin(sign_sin_q),
        .sign_cos(sign_cos_q),
        .sin_out(sin_out),
        .cos_out(cos_out)
        
    );

endmodule
