module full_circle(
   
    input signed [16:0] angle_in,
    output signed reg [16:0] reduced_angle,
    
    output reg sign_sin,
    output reg sign_cos
    );
    
always @(*) begin
    reduced_angle=0;
    
    sign_sin=0;
    sign_cos=0;
    if (angle_in>=17'sd0 && angle_in<=17'sd23040) begin //1st quadrant
        
        reduced_angle=angle_in;
        sign_sin=0;
        sign_cos=0;
        end
    else if(angle_in>17'sd23040 && angle_in<=17'sd46080) begin //2nd quadrant
    
        
        reduced_angle=17'sd46080-angle_in;
        sign_sin=0;
        sign_cos=1;
        end
   else if(angle_in>=-17'sd46080 && angle_in<=-17'sd23040) begin //3rd quadrant
        
        reduced_angle=angle_in+17'sd46080;
        sign_sin=1;
        sign_cos=1;
        
        end
   else if(angle_in>-17'sd23040 && angle_in<17'sd0) begin //4th quadrant
        
        reduced_angle=-angle_in;
        sign_sin=1;
        sign_cos=0;
        end
    end
        
endmodule
