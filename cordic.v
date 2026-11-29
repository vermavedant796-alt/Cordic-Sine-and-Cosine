module cordic (
    input clk,
    input rst_n,
    input start,
    input [3:0] n_iter,
    output load,
    output step,
    output reg [3:0] idx,
    output done
);

    parameter IDLE = 0;
    parameter LOAD = 1;
    parameter RUN  = 2;
    parameter DONE = 3;

    reg [1:0] state;
    reg [3:0] n;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            n <= 0;
            idx <= 0;
        end
        else begin
            case (state)
                IDLE: begin
                    if (start) begin
                        n <= n_iter;
                        idx <= 0;
                        state <= LOAD;
                    end
                end
                LOAD: begin
                    if (n == 0)
                        state <= DONE;
                    else
                        state <= RUN;
                end
                RUN: begin
                    if (idx == n - 1)
                        state <= DONE;
                    else
                        idx <= idx + 1;
                end
                DONE: begin
                    state <= IDLE;
                end
            endcase
        end
    end

    assign load = (state == LOAD);
    assign step = (state == RUN);
    assign done = (state == DONE);

endmodule
