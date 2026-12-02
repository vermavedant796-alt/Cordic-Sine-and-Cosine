`timescale 1ns / 1ps
module lookup_table(
    input [3:0] idx,
    output reg signed [16:0] step_angle
    

    );
    always @(*) begin
        case (idx)
        
            0:step_angle=17'd11520;
            1:step_angle=17'd6801;
            2:step_angle=17'd3593;
            3:step_angle=17'd1824;
            4:step_angle=17'd916;
            5:step_angle=17'd458;
            6:step_angle=17'd229;
            7:step_angle=17'd115;
            8:step_angle=17'd57;
            9:step_angle=17'd29;
            10:step_angle=17'd14;
            11:step_angle=17'd7;
            default:step_angle=17'd0;

            endcase
            end
endmodule
