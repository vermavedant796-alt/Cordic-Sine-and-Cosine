
`timescale 1ns / 1ps

module lookup_tabletb;

    reg [3:0] idx;
    wire signed [15:0] step_angle;

    integer i;
    integer errors;

    reg [15:0] expected [0:15];

    lookup_table DUT (
        .idx(idx),
        .step_angle(step_angle)
    );

    initial begin

        expected[0]  = 11520;
        expected[1]  = 6801;
        expected[2]  = 3593;
        expected[3]  = 1824;
        expected[4]  = 916;
        expected[5]  = 458;
        expected[6]  = 229;
        expected[7]  = 115;
        expected[8]  = 57;
        expected[9]  = 29;
        expected[10] = 14;
        expected[11] = 7;

        for (i = 12; i < 16; i = i + 1)
            expected[i] = 0;

        errors = 0;

        $display("CORDIC ROM TEST");

        for (i = 0; i < 16; i = i + 1) begin

            idx = i;
            #10;

            if (step_angle !== expected[i]) begin
                $display("FAIL: idx=%0d Expected=%0d Got=%0d",
                         i, expected[i], step_angle);
                errors = errors + 1;
            end
            else begin
                $display("PASS: idx=%0d step_angle=%0d",
                         i, step_angle);
            end

        end

        if (errors == 0)
            $display("All tests passed!");
        else
            $display("TEST FAILED! Errors = %0d", errors);

        $finish;

    end

endmodule
