`timescale 1ns / 1ps
module lookup_table(
    input [3:0] idx,
    output reg signed [15:0] step_angle
    

    );
    always @(*) begin
        case (idx)
            0:step_angle=16'd11520;
            1:step_angle=16'd6801;
            2:step_angle=16'd3593;
            3:step_angle=16'd1824;
            4:step_angle=16'd916;
            5:step_angle=16'd458;
            6:step_angle=16'd229;
            7:step_angle=16'd115;
            8:step_angle=16'd57;
            9:step_angle=16'd29;
            10:step_angle=16'd14;
            11:step_angle=16'd7;
            default:step_angle=16'd0;
            endcase
            end
endmodule
