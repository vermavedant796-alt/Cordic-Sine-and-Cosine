module datapath (
    input clk,
    input rst,
    input load,
    input step,
    input signed [15:0]  angle_in,
    input signed [15:0]  atan,
    input [3:0] idx,
    output reg signed [15:0] x,
    output reg signed [15:0] y,
    output reg signed [15:0] z
);


wire signed [15:0] x_shift = x>>> idx;
wire signed [15:0] y_shift= y>>>idx;

always @ (posedge clk, negedge rst){
    begin

        if(!rst)
            begin
                x<= 16'sd0;
                y <= 16'sd0;
                z<= 16'sd0;
            end
        
        else if(load)
            begin
                 
            x<= 16'sd9949;
            y<=0;
            z<= angle_in;

            end
        
        else if(step)
            begin
                if (z>=0) begin
                    x <= x - y_shift;
                    y<= y + x_shift;
                    z<= z- atan;                    
                end
                
                else
                    begin
                        x <= x + y_shift;
                        y<= y - x_shift;
                        z<= z+ atan;
                    end
                

            end
        
    end
}

    
endmodule