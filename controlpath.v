module controlpath(
    input            clk,
    input            rst_n,
    input            start,
    input      [3:0] n_iter,
    output           load,
    output           step,
    output reg [3:0] idx,
    output reg       done
);
    reg       busy;
    reg [3:0] n;
    assign load = !busy && start;
    assign step = busy;
    always @(posedge clk) begin
        done <= 1'b0;
        if (!rst_n) begin
            busy <= 1'b0;
            idx  <= 4'd0;
            n    <= 4'd0;
        end
        else if (load) begin
            n    <= n_iter;
            idx  <= 4'd0;
            busy <= (n_iter != 4'd0);
            done <= (n_iter == 4'd0);
        end
        else if (busy) begin
            if (idx == n - 1) begin
                busy <= 1'b0;
                done <= 1'b1;
            end
            else
                idx <= idx + 1'b1;
        end
    end
endmodule
